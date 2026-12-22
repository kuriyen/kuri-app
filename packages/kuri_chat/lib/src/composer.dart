// Where a message is written: Enter sends, @ calls somebody from a list, and
// what is not sent is kept.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'blocks.dart';
import 'chats.dart';
import 'parts.dart';
import 'strings.dart';

/// The most bytes of words sent at once: chat takes 150 000 of a message as it
/// writes one, which is more than was typed.
const maxBytes = 100000;

class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.chats,
    required this.draftKey,
    required this.members,
    required this.to,
    required this.onSend,
    this.answering,
    this.changing,
    this.onDone,
  });

  final Chats chats;

  /// What is being written is kept under this.
  final String draftKey;

  /// Who can be called here.
  final List<String> members;

  /// Whom it goes to, by name.
  final String to;

  final void Function(List<Block> blocks) onSend;

  /// The message that is answered, or changed.
  final Message? answering;
  final Message? changing;

  /// The person answers or changes nothing after all.
  final VoidCallback? onDone;

  @override
  State<Composer> createState() => ComposerState();
}

class ComposerState extends State<Composer> {
  final _words = TextEditingController();
  final _field = FocusNode();

  /// Those picked from the list, in the order they were.
  var _called = <Called>[];

  bool _tooLong = false;

  /// What `@` was typed with, those it may mean, and the one the keys are at.
  ({int at, String query})? _calling;
  int _choice = 0;

  Chats get _chats => widget.chats;
  bool get _changing => widget.changing != null;

  @override
  void initState() {
    super.initState();
    _words.addListener(_typed);
    unawaited(_load());
    // Who comes to a conversation writes in it; on a phone that would cover
    // half of it with the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_phone && _chats.host.seen.value) _backToField();
    });
  }

  bool get _phone => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  @override
  void didUpdateWidget(Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.changing?.id != oldWidget.changing?.id) unawaited(_load());
    if (widget.answering != null &&
        widget.answering?.id != oldWidget.answering?.id) {
      _backToField();
    }
  }

  @override
  void dispose() {
    _words.dispose();
    _field.dispose();
    super.dispose();
  }

  String _name(String? dot) =>
      dot == null ? ChatStrings.of(context).everyone : _chats.names.of(dot);

  /// Puts there what was being written, or the message to change.
  Future<void> _load() async {
    if (widget.changing case final m?) {
      final was = typed(m.blocks, _name);
      if (was == null) return;
      _set(was.text, was.called);
      _backToField();
      return;
    }
    final before = _words.text;
    final draft = await _chats.draft(widget.draftKey);
    // Something was typed while it was read.
    if (!mounted || _changing || _words.text != before) return;
    _set(draft.text, draft.called);
  }

  void _set(String text, List<Called> called) {
    _called = [...called];
    _words.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  String _last = '';

  void _typed() {
    final text = _words.text;
    if (text != _last) {
      _last = text;
      if (!_changing) {
        _chats.setDraft(widget.draftKey, Draft(text, _called));
      }
      if (_tooLong) setState(() => _tooLong = false);
    }
    final calling = _callingNow();
    if (calling != _calling) {
      setState(() {
        _calling = calling;
        _choice = 0;
      });
    }
  }

  /// An `@` before the cursor that begins a word, and what follows it.
  static final _at = RegExp(r'(?<![A-Za-z0-9])@([^\s@]{0,40})$');

  ({int at, String query})? _callingNow() {
    final cursor = _words.selection;
    if (!cursor.isValid || !cursor.isCollapsed) return null;
    final match = _at.firstMatch(_words.text.substring(0, cursor.start));
    if (match == null) return null;
    // One picked already, with nothing typed after it.
    if (_called.any((c) => c.name == match[1])) return null;
    return (at: match.start, query: match[1]!);
  }

  List<Called> get _choices {
    final query = _calling?.query.toLowerCase();
    if (query == null) return const [];
    final others = [
      for (final id in widget.members)
        if (!_chats.names.isMe(id)) (name: _chats.names.of(id), dot: id),
    ];
    return [
      ...others,
      if (others.length > 1) (name: _name(null), dot: null),
    ].where((c) => c.name.toLowerCase().contains(query)).take(6).toList();
  }

  void _pick(Called who) {
    final calling = _calling!;
    final text = _words.text;
    final before = '${text.substring(0, calling.at)}@${who.name} ';
    _called = [..._called, who];
    _words.value = TextEditingValue(
      text: before + text.substring(calling.at + 1 + calling.query.length),
      selection: TextSelection.collapsed(offset: before.length),
    );
    _backToField();
  }

  void _send() {
    final blocks = blocksOf(_words.text, _called);
    if (blocks.isEmpty) return;
    if (utf8.encode(_words.text).length > maxBytes) {
      setState(() => _tooLong = true);
      return;
    }
    if (!_changing) _set('', const []);
    widget.onSend(blocks);
    _backToField();
  }

  /// Lets the person write on, except with a screen reader. In a browser its
  /// focus stays on what was pressed, and what is typed into a field that
  /// was given Flutter's focus alone is lost (Flutter 3.47).
  void _backToField() {
    if (!SemanticsBinding.instance.semanticsEnabled) _field.requestFocus();
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    // While an input method puts a word together, the keys are its own.
    final composing = _words.value.composing;
    if (event is KeyUpEvent || (composing.isValid && !composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final enter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    final choices = _choices;
    if (choices.isNotEmpty) {
      switch (key) {
        case LogicalKeyboardKey.arrowDown:
          setState(() => _choice = (_choice + 1) % choices.length);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowUp:
          setState(() => _choice = (_choice - 1) % choices.length);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.escape:
          setState(() => _calling = null);
          return KeyEventResult.handled;
        case _ when enter || key == LogicalKeyboardKey.tab:
          if (event is KeyDownEvent) {
            _pick(choices[_choice.clamp(0, choices.length - 1)]);
          }
          return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.escape && widget.onDone != null) {
      widget.onDone!();
      return KeyEventResult.handled;
    }
    if (_phone || !enter || HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _send();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    final choices = _choices;
    final about = switch ((widget.changing, widget.answering)) {
      (_?, _) => words.changing,
      (_, final m?) => words.answering(
        _chats.names.isMe(m.by) ? words.you : _chats.names.of(m.by),
      ),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (choices.isNotEmpty)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, who) in choices.indexed)
                  ListTile(
                    dense: true,
                    selected: i == _choice,
                    selectedTileColor: wab.accentColor.withValues(alpha: 0.18),
                    leading: Sign(
                      dot: who.dot == null ? null : _chats.names[who.dot!],
                      group: who.dot == null,
                      size: 26,
                    ),
                    title: Text(who.name),
                    onTap: () => _pick(who),
                  ),
              ],
            ),
          ),
        if (about != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              children: [
                Icon(
                  _changing ? Icons.edit_outlined : Icons.reply,
                  size: 16,
                  color: wab.mutedColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    about,
                    style: TextStyle(color: wab.mutedColor),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: words.cancel,
                  iconSize: 18,
                  onPressed: widget.onDone,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onKeyEvent: _key,
                  child: TextField(
                    controller: _words,
                    focusNode: _field,
                    minLines: 1,
                    maxLines: 8,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: words.write(widget.to),
                      hintMaxLines: 1,
                      errorText: _tooLong ? words.tooLong : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: _changing ? words.save : words.send,
                onPressed: _send,
                icon: Icon(_changing ? Icons.check : Icons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// What more than one of the notes' pages is drawn with.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'paper.dart';
import 'strings.dart';

/// Someone's sign: the first letter of their name; an agent's is a robot, so
/// that nobody takes one for a person.
class Sign extends StatelessWidget {
  const Sign({super.key, this.dot, this.size = 28});

  final Dot? dot;
  final double size;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final name = dot?.name ?? '';
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: wab.lineColor.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: dot?.kind == DotKind.agent
            ? Icon(
                Icons.smart_toy_outlined,
                size: size * 0.55,
                color: wab.textColor,
              )
            : Text(
                name.isEmpty ? '' : name.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size * 0.45, color: wab.textColor),
              ),
      ),
    );
  }
}

void tell(
  BuildContext context,
  String text, {
  String? action,
  VoidCallback? then,
}) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      duration: Duration(seconds: action == null ? 5 : 8),
      persist: false,
      action: action == null
          ? null
          : SnackBarAction(label: action, onPressed: then!),
    ),
  );

/// Something the person is to know now, across the page.
class Band extends StatelessWidget {
  const Band(this.text, {super.key, this.actions = const [], this.bad = false});

  final String text;
  final List<Widget> actions;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: wab.lineColor)),
        ),
        // Large letters leave no room beside what is said.
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            Text(text, style: bad ? TextStyle(color: wab.sealInkColor) : null),
            ...actions,
          ],
        ),
      ),
    );
  }
}

// What may be written.

/// Characters that a line may not have, but for the end of it.
final _control = RegExp('[\u0000-\u0009\u000B-\u001F\u007F-\u009F]');

/// Lets a field have lines of [most] characters each, as services count them,
/// and nothing in them that is not to be read.
class Lines extends TextInputFormatter {
  Lines(this.most);

  final int most;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String clean(String text) => text
        .replaceAll('\r\n', '\n')
        .replaceAllMapped(_control, (m) => m[0] == '\t' ? ' ' : '')
        .split('\n')
        .map(
          (line) => line.runes.length <= most
              ? line
              : String.fromCharCodes(line.runes.take(most)),
        )
        .join('\n');
    final text = clean(newValue.text);
    if (text == newValue.text) return newValue;
    final end = newValue.selection.end.clamp(0, newValue.text.length);
    final at = clean(newValue.text.substring(0, end)).length;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at.clamp(0, text.length)),
    );
  }
}

/// Lets a field have [most] bytes, as the service counts a note's words.
class MostBytes extends TextInputFormatter {
  MostBytes(this.most);

  final int most;

  bool _fits(String text) =>
      text.length * 3 <= most || utf8.encode(text).length <= most;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => _fits(newValue.text) || newValue.text.length <= oldValue.text.length
      ? newValue
      : oldValue;
}

/// The words of [paper] that are at [at], in a field. What the person writes
/// goes to the paper at once, which sends it when they pause or go elsewhere.
class WordsField extends StatefulWidget {
  const WordsField({
    super.key,
    required this.paper,
    required this.at,
    required this.label,
    this.hint,
    this.style,
    this.most,
    this.expands = false,
    this.lines = false,
    this.focus,
    this.starts = false,
    this.onLines,
    this.onDone,
    this.padding = const EdgeInsets.symmetric(vertical: 10),
  });

  final Paper paper;
  final String at;

  /// What it is, for whoever does not see where it stands.
  final String label;
  final String? hint;
  final TextStyle? style;
  final TextInputFormatter? most;

  /// It takes all the room there is.
  final bool expands;

  /// It goes on in the next line where it is long.
  final bool lines;
  final FocusNode? focus;

  /// The keyboard goes there as it comes.
  final bool starts;

  /// Lines were written where there may be one: the first stays, and these
  /// are the others.
  final void Function(List<String> more)? onLines;

  /// The person is through with a field of one line.
  final VoidCallback? onDone;
  final EdgeInsets padding;

  @override
  State<WordsField> createState() => _WordsFieldState();
}

class _WordsFieldState extends State<WordsField> {
  late final _text = TextEditingController(
    text: widget.paper.wordsAt(widget.at),
  );
  late final FocusNode _focus = widget.focus ?? FocusNode();

  @override
  void initState() {
    super.initState();
    widget.paper.addListener(_heard);
    _focus.addListener(_left);
    if (widget.starts) {
      // The button that was pressed may have the keyboard: a field that only
      // takes it where nobody has it stays without.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    widget.paper.removeListener(_heard);
    _focus.removeListener(_left);
    if (widget.focus == null) _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _left() {
    if (!_focus.hasFocus) widget.paper.flush(widget.at);
  }

  /// It says something else, which nobody wrote in this field.
  void _heard() {
    final now = widget.paper.wordsAt(widget.at);
    if (now == _text.text) return;
    final at = _text.selection.end.clamp(0, now.length);
    _text.value = TextEditingValue(
      text: now,
      selection: TextSelection.collapsed(offset: at),
    );
  }

  void _wrote(String text) {
    if (widget.onLines case final onLines? when text.contains('\n')) {
      final [first, ...more] = text.split('\n');
      _text.value = TextEditingValue(
        text: first,
        selection: TextSelection.collapsed(offset: first.length),
      );
      widget.paper
        ..write(widget.at, first)
        ..flush(widget.at);
      onLines(more);
      return;
    }
    widget.paper.write(widget.at, text);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: TextField(
      controller: _text,
      focusNode: _focus,
      expands: widget.expands,
      maxLines: widget.expands || widget.lines ? null : 1,
      textAlignVertical: widget.expands ? TextAlignVertical.top : null,
      style: widget.style,
      selectAllOnFocus: false,
      inputFormatters: [?widget.most],
      onChanged: _wrote,
      onSubmitted: widget.onDone == null ? null : (_) => widget.onDone!(),
      decoration: InputDecoration(
        hintText: widget.hint,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        isDense: true,
        contentPadding: widget.padding,
      ),
    ),
  );
}

/// Under words that the person wrote, and that are not at the home because of
/// something they have to settle.
class Unsettled extends StatelessWidget {
  const Unsettled({super.key, required this.paper, required this.at});

  final Paper paper;
  final String at;

  @override
  Widget build(BuildContext context) {
    final words = NoteStrings.of(context);
    final wab = WabColors.of(context);
    final draft = paper.draft(at);
    if (draft?.refused case final why?) {
      return Semantics(
        container: true,
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '${words.notSaved}. ${words.why(why)}',
            style: small(context).copyWith(color: wab.sealInkColor),
          ),
        ),
      );
    }
    if (draft == null || !draft.parted) return const SizedBox.shrink();
    final theirs = paper.theirs(at);
    return Semantics(
      container: true,
      liveRegion: true,
      explicitChildNodes: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(border: Border.all(color: wab.sealInkColor)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(words.parted, style: TextStyle(color: wab.sealInkColor)),
            const SizedBox(height: 8),
            Text(
              theirs.isEmpty ? words.nowEmpty : words.nowSays,
              style: small(context),
            ),
            if (theirs.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  primary: false,
                  child: SelectionArea(child: Text(theirs)),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () => paper.keepMine(at),
                  child: Text(words.keepMine),
                ),
                TextButton(
                  onPressed: () => paper.takeTheirs(at),
                  child: Text(words.takeTheirs),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final _link = RegExp(r'https?://[^\s<>"，。；、）】」]+[^\s<>"，。；、）】」.,;:!?)\]]');

/// The web addresses in [text], each once.
List<Uri> linksIn(String text) => {
  for (final m in _link.allMatches(text))
    if (Uri.tryParse(m[0]!) case final uri? when uri.host.isNotEmpty) uri,
}.toList();

/// An address in short: where it is, and how it goes on.
String shortOf(Uri link) {
  final path = link.path == '/' ? '' : link.path;
  final all = '${link.host}$path';
  return all.length <= 40 ? all : '${all.substring(0, 39)}…';
}

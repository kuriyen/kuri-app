// One conversation on screen: its messages, the newest at the bottom, and
// where the person writes.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'blocks.dart';
import 'chats.dart';
import 'composer.dart';
import 'parts.dart';
import 'strings.dart';
import 'talk.dart';

/// The emoji offered to react with; any that somebody used is a press away
/// too.
const quickReactions = ['👍', '❤️', '😂', '🎉', '😮', '😢'];

/// Someone who goes on within this time is not named again.
const _oneBreath = Duration(minutes: 5);

/// How far from the newest message still counts as being at it.
const _near = 24.0;

/// What the list of messages is made of.
sealed class _Row {
  const _Row();

  /// Null for one that has nothing to keep.
  Key? get key => null;
}

final class _Day extends _Row {
  const _Day(this.at);
  final DateTime at;
}

final class _New extends _Row {
  const _New();
}

final class _Said extends _Row {
  const _Said(this.message, {required this.named});
  final Message message;

  /// Whether it says who said it: the first of several in one breath.
  final bool named;

  @override
  Key get key => ValueKey(message.id);
}

final class _OnItsWay extends _Row {
  const _OnItsWay(this.unsent);
  final Unsent unsent;

  @override
  Key get key => ValueKey(unsent.id);
}

class TalkView extends StatefulWidget {
  const TalkView({
    super.key,
    required this.chats,
    required this.talk,
    this.to,
    this.onThere,
  });

  final Chats chats;
  final Talk talk;

  /// The message to bring before the person; the newest if none is named.
  final String? to;

  /// It is there, or was not to be found.
  final VoidCallback? onThere;

  @override
  State<TalkView> createState() => _TalkViewState();
}

class _TalkViewState extends State<TalkView> {
  final _scroll = ScrollController();
  Message? _answering;
  Message? _changing;

  /// The last message shown while the person reads further up. Those after it
  /// wait below, so that what they read does not move.
  String? _upTo;

  /// The message being brought before the person, and the one that was.
  late String? _to = widget.to;
  String? _lit;
  Timer? _dim;

  /// Whether that takes long enough to be told.
  bool _slow = false;
  bool _reaching = false;

  /// The messages that have a row now, though perhaps not one in sight.
  final _built = <String, BuildContext>{};

  Chats get _chats => widget.chats;
  Talk get _talk => widget.talk;

  @override
  void didUpdateWidget(TalkView old) {
    super.didUpdateWidget(old);
    if (widget.to != null && widget.to != old.to) {
      _to = widget.to;
      _look();
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
    _chats.host.seen.addListener(_look);
    _talk.addListener(_look);
    _talk.opened();
    _look();
  }

  @override
  void dispose() {
    _chats.host.seen.removeListener(_look);
    _talk
      ..removeListener(_look)
      ..closed();
    _scroll.dispose();
    _dim?.cancel();
    super.dispose();
  }

  bool get _atEnd => !_scroll.hasClients || _scroll.position.pixels <= _near;

  void _scrolled() {
    final position = _scroll.position;
    if (position.extentAfter < 600) unawaited(_talk.older());
    final upTo = _atEnd ? null : _upTo ?? _talk.messages.lastOrNull?.id;
    if (upTo != _upTo) {
      setState(() => _upTo = upTo);
      _look();
    }
  }

  bool _looking = false;

  /// Once what is there is drawn: tells the home how far the person has read,
  /// and asks for more where the messages do not fill the page.
  void _look() {
    if (_looking) return;
    _looking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _looking = false;
      if (!mounted || !_talk.loaded) return;
      // What they come for is not the newest: that is not read by this.
      if (_to != null) return unawaited(_reach());
      if (_scroll.hasClients && _scroll.position.maxScrollExtent <= 0) {
        unawaited(_talk.older());
      }
      if (_chats.host.seen.value && _upTo == null && _atEnd) {
        unawaited(_talk.look());
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _reach() async {
    if (_reaching) return;
    _reaching = true;
    final slow = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _slow = true);
    });
    while (_to != null) {
      final to = _to!;
      bool wanted() => mounted && _to == to;
      String Function(ChatStrings words)? why;
      try {
        if (await _talk.reach(to, wanted: wanted)) {
          await _bring(to, wanted);
        } else if (!_talk.gone) {
          why = (words) => words.messageGone;
        }
      } on BackendError catch (e) {
        why = (words) => words.why(e);
      }
      if (!mounted) break;
      if (_to != to) continue;
      if (why?.call(ChatStrings.of(context)) case final why?) {
        tell(context, why);
      }
      _to = null;
      widget.onThere?.call();
    }
    slow.cancel();
    _reaching = false;
    if (!mounted) return;
    setState(() => _slow = false);
    _look();
  }

  /// Scrolls to the message [to], which is here. How far that is, is known
  /// only once what is between has been laid out: it goes by how high those
  /// before it were, till there is a row for it.
  Future<void> _bring(String to, bool Function() wanted) async {
    if (!wanted()) return;
    _dim?.cancel();
    setState(() => _lit = to);
    for (var i = 0; i < 200; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!wanted() || !_scroll.hasClients) return;
      if (_built[to] case final row? when row.mounted) {
        await Scrollable.ensureVisible(row, alignment: 0.5);
        break;
      }
      final at = {for (final (i, m) in _talk.messages.indexed) m.id: i};
      final built = [for (final id in _built.keys) ?at[id]]..sort();
      final target = at[to];
      if (target == null) return;
      // Past the end, before that is known.
      if (built.isEmpty) continue;
      final position = _scroll.position;
      final screen = position.viewportDimension;
      final each = (position.pixels + screen) / (at.length - built.first);
      final away = target < built.first
          ? math.max((built.first - target) * each, screen / 2)
          : -math.max((target - built.last) * each, screen / 2);
      _scroll.jumpTo(
        (position.pixels + away).clamp(0, position.maxScrollExtent),
      );
    }
    _dim = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lit = null);
    });
  }

  void _toEnd() {
    setState(() => _upTo = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      _look();
    });
  }

  Future<void> _try(Future<void> Function() what) async {
    try {
      await what();
    } on BackendError catch (e) {
      if (mounted) tellTrouble(context, e);
    }
  }

  void _send(List<Block> blocks) {
    if (_changing case final m?) return unawaited(_change(m, blocks));
    _talk.say(blocks, replyTo: _answering?.id);
    setState(() => _answering = null);
    _toEnd();
  }

  bool _saving = false;

  /// What was written stays where it is until the home has it: it may refuse,
  /// or be out of reach.
  Future<void> _change(Message m, List<Block> blocks) async {
    if (_saving) return;
    _saving = true;
    await _try(() async {
      if (!listEquals(blocks, m.blocks)) await _talk.edit(m, blocks);
      if (mounted && _changing?.id == m.id) setState(() => _changing = null);
    });
    _saving = false;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// The rows from the oldest, and how many messages wait below them.
  (List<_Row>, int) _rows() {
    final rows = <_Row>[];
    Message? before;
    var waiting = 0;
    var past = false;
    for (final m in _talk.messages) {
      if (past) {
        waiting++;
        continue;
      }
      final another = before == null || !_sameDay(before.at, m.at);
      final fresh = m.id == _talk.firstUnread;
      if (another) rows.add(_Day(m.at));
      if (fresh) rows.add(const _New());
      rows.add(
        _Said(
          m,
          named:
              another ||
              fresh ||
              before.by != m.by ||
              m.replyTo != null ||
              m.at.difference(before.at) > _oneBreath,
        ),
      );
      before = m;
      past = m.id == _upTo;
    }
    if (!past) rows.addAll(_talk.unsent.map(_OnItsWay.new));
    return (rows, waiting);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_talk, _chats.names]),
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _messages(context)),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _width),
            child: Composer(
              key: ValueKey(_talk.id),
              chats: _chats,
              draftKey: _talk.id,
              members: _talk.conversation.members,
              to: _chats.titleOf(_talk.conversation),
              onSend: _send,
              answering: _answering,
              changing: _changing,
              onDone: _answering == null && _changing == null
                  ? null
                  : () => setState(() => _answering = _changing = null),
            ),
          ),
        ),
      ],
    ),
  );

  static const _width = 820.0;

  Widget _messages(BuildContext context) {
    final words = ChatStrings.of(context);
    if (!_talk.loaded) {
      return switch (_talk.trouble) {
        null => const Center(child: CircularProgressIndicator()),
        final trouble => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(words.why(trouble)),
              TextButton(onPressed: _talk.load, child: Text(words.tryAgain)),
            ],
          ),
        ),
      };
    }
    final (rows, waiting) = _rows();
    if (rows.isEmpty) {
      return Empty(
        icon: Icons.chat_bubble_outline,
        title: words.said,
        body: words.saidWhy,
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.max(12.0, (box.maxWidth - _width) / 2);
        return Stack(
          children: [
            // Both have a place of their own: a stack is as wide as what has
            // none.
            Positioned.fill(
              child: ListView.builder(
                controller: _scroll,
                reverse: true,
                padding: EdgeInsets.fromLTRB(side, 16, side, 12),
                itemCount: rows.length + 1,
                // What is said moves all that was said before it. Each stays
                // the same row, with its menu open and its words chosen.
                findChildIndexCallback: (key) {
                  final at = rows.lastIndexWhere((r) => r.key == key);
                  return at < 0 ? null : rows.length - 1 - at;
                },
                itemBuilder: (context, i) => i == rows.length
                    ? _top(context)
                    : _row(context, rows[rows.length - 1 - i]),
              ),
            ),
            if (_slow && _to != null)
              Positioned(
                left: 0,
                right: 0,
                top: 8,
                child: Center(
                  child: Chip(
                    avatar: const CircularProgressIndicator(strokeWidth: 2),
                    label: Text(words.finding),
                    deleteButtonTooltipMessage: words.stop,
                    onDeleted: () => setState(() => _to = null),
                  ),
                ),
              ),
            if (_upTo != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Center(
                  child: ActionChip(
                    avatar: const Icon(Icons.arrow_downward, size: 18),
                    label: Text(
                      waiting == 0 ? words.toEnd : words.newBelow(waiting),
                    ),
                    onPressed: _toEnd,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _top(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Center(
      child: _talk.fromStart
          ? Text(
              ChatStrings.of(context).beginning,
              style: TextStyle(color: WabColors.of(context).mutedColor),
            )
          : SizedBox.square(
              dimension: 20,
              child: _talk.loadingOlder
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : null,
            ),
    ),
  );

  Widget _row(BuildContext context, _Row row) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    return switch (row) {
      _Day(:final at) => _Line(
        words.day(at, _chats.now()),
        color: wab.mutedColor,
      ),
      _New() => _Line(words.fresh, color: wab.sealColor),
      _Said(:final message, :final named) => MessageRow(
        key: row.key,
        chats: _chats,
        talk: _talk,
        message: message,
        named: named,
        lit: message.id == _lit,
        built: _built,
        onAnswer: () => setState(() {
          _changing = null;
          _answering = message;
        }),
        onChange: () => setState(() {
          _answering = null;
          _changing = message;
        }),
        act: _try,
      ),
      _OnItsWay(:final unsent) => _UnsentRow(
        key: row.key,
        chats: _chats,
        talk: _talk,
        unsent: unsent,
      ),
    };
  }
}

/// A line across the page with a word in it.
class _Line extends StatelessWidget {
  const _Line(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(child: Divider(color: color.withValues(alpha: 0.4))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: WabColors.of(context).mutedColor,
            ),
          ),
        ),
        Expanded(child: Divider(color: color.withValues(alpha: 0.4))),
      ],
    ),
  );
}

const _signSize = 36.0;
const _signGap = 10.0;

class MessageRow extends StatefulWidget {
  const MessageRow({
    super.key,
    required this.chats,
    required this.talk,
    required this.message,
    required this.named,
    required this.lit,
    required this.built,
    required this.onAnswer,
    required this.onChange,
    required this.act,
  });

  final Chats chats;
  final Talk talk;
  final Message message;
  final bool named;

  /// Whether it is the one they came for.
  final bool lit;

  /// Where it says that it is there, for as long as it is.
  final Map<String, BuildContext> built;
  final VoidCallback onAnswer;
  final VoidCallback onChange;

  /// Does something that the home may refuse, and says so if it does.
  final Future<void> Function(Future<void> Function() what) act;

  @override
  State<MessageRow> createState() => _MessageRowState();
}

class _MessageRowState extends State<MessageRow> {
  final _menu = MenuController();
  bool _over = false;
  bool _open = false;

  Message get m => widget.message;
  Chats get _chats => widget.chats;

  @override
  void initState() {
    super.initState();
    widget.built[m.id] = context;
  }

  @override
  void dispose() {
    if (widget.built[m.id] == context) widget.built.remove(m.id);
    super.dispose();
  }

  String _name(String? dot) =>
      dot == null ? ChatStrings.of(context).everyone : _chats.names.of(dot);

  void _react(String emoji) {
    _menu.close();
    final mine = m.reactions.any((r) => r.emoji == emoji && r.mine);
    unawaited(widget.act(() => widget.talk.react(m, emoji, on: !mine)));
  }

  void _copy() => unawaited(
    Clipboard.setData(
      ClipboardData(
        text: typed(m.blocks, _name)?.text ?? inOneLine(m.blocks, _name),
      ),
    ),
  );

  List<Widget> _choices(ChatStrings words) {
    final mine = _chats.names.isMe(m.by);
    return [
      if (!m.recalled)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final emoji in quickReactions)
                IconButton(
                  tooltip: words.react(emoji),
                  onPressed: () => _react(emoji),
                  icon: Text(emoji, style: const TextStyle(fontSize: 18)),
                ),
            ],
          ),
        ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.reply),
        onPressed: widget.onAnswer,
        child: Text(words.reply),
      ),
      if (!m.recalled)
        MenuItemButton(
          leadingIcon: const Icon(Icons.copy),
          onPressed: _copy,
          child: Text(words.copy),
        ),
      if (mine && !m.recalled && typed(m.blocks, _name) != null)
        MenuItemButton(
          leadingIcon: const Icon(Icons.edit_outlined),
          onPressed: widget.onChange,
          child: Text(words.edit),
        ),
      if (mine && !m.recalled)
        MenuItemButton(
          leadingIcon: const Icon(Icons.undo),
          onPressed: () => unawaited(widget.act(() => widget.talk.recall(m))),
          child: Text(words.takeBack),
        ),
    ];
  }

  /// What this message answers, in one line.
  Widget _answered(BuildContext context, String id) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    final to = widget.talk.messages.where((x) => x.id == id).firstOrNull;
    final text = switch (to) {
      null => words.earlier,
      Message(recalled: true) => '${_name(to.by)}: ${words.takenBack}',
      _ => '${_name(to.by)}: ${inOneLine(to.blocks, _name)}',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Icon(Icons.reply, size: 14, color: wab.mutedColor),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: wab.mutedColor),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    final dot = _chats.names[m.by];
    final mine = _chats.names.isMe(m.by);
    final calls =
        !mine && !m.recalled && (m.callsAll || m.calls.any(_chats.names.isMe));
    final time = Text(
      ChatStrings.clock(m.at),
      style: TextStyle(fontSize: 12, color: wab.mutedColor),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (m.replyTo case final id?) _answered(context, id),
        if (widget.named)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  dot?.name ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (dot?.kind == DotKind.agent)
                  Text(
                    words.agentOf(
                      dot!.agentOf == null ? '' : _chats.names.of(dot.agentOf!),
                    ),
                    style: TextStyle(fontSize: 12, color: wab.mutedColor),
                  ),
                time,
              ],
            ),
          ),
        if (m.recalled)
          Text(
            words.takenBack,
            style: TextStyle(
              color: wab.mutedColor,
              fontStyle: FontStyle.italic,
            ),
          )
        else
          Said(
            blocks: m.blocks,
            names: _chats.names,
            openLink: _chats.host.openLink,
            after: m.edited ? words.edited : null,
          ),
        if (m.reactions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final r in m.reactions)
                  Tooltip(
                    message: words.whoReacted([
                      for (final id in r.by) _name(id),
                    ], r.count - r.by.length),
                    child: FilterChip(
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      selected: r.mine,
                      label: Text('${r.emoji} ${r.count}'),
                      onSelected: (_) => _react(r.emoji),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: () => _menu.open(),
        child: Container(
          margin: EdgeInsets.only(top: widget.named ? 10 : 0),
          padding: const EdgeInsets.fromLTRB(6, 3, 0, 3),
          decoration: BoxDecoration(
            color: widget.lit
                ? wab.accentColor.withValues(alpha: 0.34)
                : calls
                ? wab.accentColor.withValues(alpha: 0.14)
                : _over || _open
                ? wab.lineColor.withValues(alpha: 0.12)
                : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _signSize,
                child: widget.named ? Sign(dot: dot, size: _signSize) : null,
              ),
              const SizedBox(width: _signGap),
              Expanded(child: body),
              MenuAnchor(
                controller: _menu,
                onOpen: () => setState(() => _open = true),
                onClose: () {
                  if (mounted) setState(() => _open = false);
                },
                menuChildren: _choices(words),
                // Seen when the pointer is here or the keys are, and always
                // there for whoever has the page read out.
                child: _MenuButton(
                  shown: _over || _open,
                  tooltip: words.more,
                  onPressed: () => _menu.isOpen ? _menu.close() : _menu.open(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuButton extends StatefulWidget {
  const _MenuButton({
    required this.shown,
    required this.tooltip,
    required this.onPressed,
  });

  final bool shown;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<_MenuButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: widget.shown || _focused ? 1 : 0,
    alwaysIncludeSemantics: true,
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (on) => setState(() => _focused = on),
      child: IconButton(
        tooltip: widget.tooltip,
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        onPressed: widget.onPressed,
        icon: const Icon(Icons.more_horiz),
      ),
    ),
  );
}

/// Something the person wrote that the home has not said it has.
class _UnsentRow extends StatelessWidget {
  const _UnsentRow({
    super.key,
    required this.chats,
    required this.talk,
    required this.unsent,
  });

  final Chats chats;
  final Talk talk;
  final Unsent unsent;

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    final failed = unsent.failed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6 + _signSize + _signGap, 6, 0, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Said(
            blocks: unsent.blocks,
            names: chats.names,
            openLink: chats.host.openLink,
            style: TextStyle(color: wab.mutedColor),
          ),
          if (failed == null)
            Text(
              words.sending,
              style: TextStyle(fontSize: 12, color: wab.mutedColor),
            )
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 16, color: wab.sealColor),
                const SizedBox(width: 6),
                Text(
                  '${words.notSent} ${words.why(failed)}',
                  style: const TextStyle(fontSize: 12),
                ),
                TextButton(
                  onPressed: () => talk.sendAgain(unsent),
                  child: Text(words.tryAgain),
                ),
                TextButton(
                  onPressed: () => talk.discard(unsent),
                  child: Text(words.discard),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

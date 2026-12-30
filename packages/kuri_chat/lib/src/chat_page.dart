// Chat's page: the conversations, and the one the person is in; beside each
// other where there is room, one at a time where there is not. Which one is
// the app's place: `c/ID`, `c/ID/m/MESSAGE` for one message of it, or `with/DOT` for the direct one with somebody.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'blocks.dart';
import 'chats.dart';
import 'composer.dart';
import 'names.dart';
import 'parts.dart';
import 'people.dart';
import 'strings.dart';
import 'talk_view.dart';

/// At this width and wider the list and a conversation stand side by side.
const besideWidth = 760.0;
const _listWidth = 300.0;

/// A conversation, as a shell is told of it: [others] are the dots in it but
/// who is here, and a [group] may be of two as well.
typedef Among = ({String conversation, List<String> others, bool group});

/// What a shell puts at the top of a conversation, beside what it is called;
/// null for nothing.
typedef AtTop = Widget? Function(BuildContext context, Among among);

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.chats,
    required this.who,
    this.atNew,
    this.atTop,
    this.withMessage,
    this.ofLink,
  });

  final Chats chats;
  final Who who;
  final AtNew? atNew;
  final AtTop? atTop;
  final WithMessage? withMessage;
  final OfLink? ofLink;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  Chats get _chats => widget.chats;
  Host get _host => _chats.host;

  /// The person came to the conversation from the list, in this page.
  bool _fromList = false;

  @override
  void initState() {
    super.initState();
    _host.seen.addListener(_look);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final words = ChatStrings.of(context);
    _chats.preview = (c, m) => previewOf(words, _chats.names, c, m);
  }

  @override
  void dispose() {
    _host.seen.removeListener(_look);
    super.dispose();
  }

  void _look() {
    if (_host.seen.value) _chats.look();
  }

  void _goTo(Conversation c, {bool replace = false}) {
    _fromList = true;
    _host.go('c/${c.id}', replace: replace);
  }

  void _back() {
    if (_fromList) {
      _fromList = false;
      _host.back();
    } else {
      _host.go('', replace: true);
    }
  }

  Future<void> _new() async {
    final picked = await pickPeople(
      context,
      who: widget.who,
      names: _chats.names,
    );
    if (picked == null || !mounted) return;
    try {
      final c = picked.dots.length == 1
          ? await _chats.begin(picked.dots.single.id)
          : await _chats.beginGroup(picked.name, [
              for (final d in picked.dots) d.id,
            ]);
      if (mounted) _goTo(c);
    } on BackendError catch (e) {
      if (mounted) tellTrouble(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_chats, _chats.names, _host.place]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= besideWidth;
        final place = _host.place.value;
        final pane = _pane(context, place, wide);
        if (!wide) return pane ?? _list(context, null);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _listWidth,
              child: Apart(child: _list(context, place)),
            ),
            VerticalDivider(width: 1, color: WabColors.of(context).lineColor),
            Expanded(
              child: Apart(
                child:
                    pane ??
                    Empty(
                      icon: Icons.forum_outlined,
                      title: ChatStrings.of(context).choose,
                      body: ChatStrings.of(context).chooseOne,
                    ),
              ),
            ),
          ],
        );
      },
    ),
  );

  /// The conversation [place] names, or what stands in its stead; none at the
  /// app's start.
  Widget? _pane(BuildContext context, String place, bool wide) {
    if (place.startsWith('c/')) {
      final (id, to) = _named(place);
      final c = _chats[id];
      if (c != null) return _open(context, c, wide, to: to);
      return _Finding(
        key: ValueKey(place),
        chats: _chats,
        find: () => _chats.asked(() => _chats.client.get(id)),
        onBack: wide ? null : _back,
      );
    }
    if (place.startsWith('with/')) {
      final String dot;
      try {
        dot = Uri.decodeComponent(place.substring(5));
      } on ArgumentError {
        return null;
      }
      final c = _chats.withDot(dot);
      if (c != null) return _open(context, c, wide);
      return _Begin(
        key: ValueKey(place),
        chats: _chats,
        dot: dot,
        onBegun: (c) => _goTo(c, replace: true),
        onBack: wide ? null : _back,
      );
    }
    return null;
  }

  /// The conversation that a place names, and the message of it.
  static (String, String?) _named(String place) {
    final named = place.substring(2);
    final at = named.indexOf('/m/');
    if (at < 0) return (named, null);
    final message = named.substring(at + 3);
    return (named.substring(0, at), message.isEmpty ? null : message);
  }

  Widget _open(BuildContext context, Conversation c, bool wide, {String? to}) {
    final words = ChatStrings.of(context);
    final talk = _chats.talk(c);
    final other = c.isGroup ? null : _chats.names[_chats.otherOf(c)];
    return Column(
      children: [
        _Bar(
          onBack: wide ? null : _back,
          sign: Someone(
            dot: other?.id,
            sign: true,
            child: Sign(dot: other, group: c.isGroup, size: 32),
          ),
          title: _chats.titleOf(c),
          under: c.isGroup
              ? words.people(c.members.length)
              : _whose(words, _chats.names, other),
          actions: [
            ?widget.atTop?.call(context, (
              conversation: c.id,
              others: [
                for (final dot in c.members)
                  if (!_chats.names.isMe(dot)) dot,
              ],
              group: c.isGroup,
            )),
            IconButton(
              tooltip: words.about,
              icon: const Icon(Icons.info_outline),
              onPressed: () => unawaited(
                showAbout(context, chats: _chats, talk: talk, who: widget.who),
              ),
            ),
          ],
        ),
        Expanded(
          child: TalkView(
            key: ValueKey(c.id),
            chats: _chats,
            talk: talk,
            to: to,
            atNew: widget.atNew,
            withMessage: widget.withMessage,
            ofLink: widget.ofLink,
            // The place is the conversation's from then on: named again, the
            // message is gone to again.
            onThere: () {
              if (_host.seen.value && _host.place.value == 'c/${c.id}/m/$to') {
                _host.go('c/${c.id}', replace: true);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _list(BuildContext context, String? place) {
    final words = ChatStrings.of(context);
    final trouble = _chats.trouble;
    final all = _chats.conversations;
    final Widget body;
    if (all.isEmpty && trouble == null && !_chats.loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (all.isEmpty && trouble == null) {
      body = Empty(
        icon: Icons.forum_outlined,
        title: words.none,
        body: words.noneYet,
      );
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 300) unawaited(_chats.more());
          return false;
        },
        child: ListView(
          children: [
            for (final c in all)
              _ConversationTile(
                key: ValueKey(c.id),
                chats: _chats,
                conversation: c,
                chosen:
                    place == 'c/${c.id}' ||
                    (place?.startsWith('c/${c.id}/m/') ?? false) ||
                    (!c.isGroup &&
                        place ==
                            'with/${Uri.encodeComponent(_chats.otherOf(c))}'),
                preview: c.last == null
                    ? ''
                    : previewOf(words, _chats.names, c, c.last!),
                onTap: () => _goTo(c),
              ),
            if (_chats.hasMore)
              Center(
                child: _chats.loadingMore
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(),
                      )
                    : TextButton(
                        onPressed: _chats.more,
                        child: Text(words.more),
                      ),
              ),
          ],
        ),
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    words.chat,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: words.newTalk,
                  icon: const Icon(Icons.edit_square),
                  onPressed: _new,
                ),
              ],
            ),
          ),
          if (trouble != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(words.why(trouble)),
                  TextButton(
                    onPressed: () {
                      _chats.look();
                      unawaited(_chats.refresh());
                    },
                    child: Text(
                      trouble.code == 'too_many_streams'
                          ? words.goOn
                          : words.tryAgain,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Whose agent [dot] is; null for a person, and for one not known yet.
String? _whose(ChatStrings words, Names names, Dot? dot) => switch (dot) {
  Dot(kind: DotKind.agent, :final agentOf) => words.agentOf(
    agentOf == null ? '' : names.of(agentOf),
  ),
  _ => null,
};

class _Bar extends StatelessWidget {
  const _Bar({
    required this.title,
    this.sign,
    this.under,
    this.onBack,
    this.actions = const [],
  });

  final String title;
  final Widget? sign;
  final String? under;
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.fromLTRB(onBack == null ? 20 : 4, 6, 8, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: wab.lineColor)),
      ),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: ChatStrings.of(context).back,
              icon: const Icon(Icons.arrow_back),
              onPressed: onBack,
            ),
          if (sign != null) ...[sign!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (under != null)
                  Text(
                    under!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: wab.mutedColor),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    super.key,
    required this.chats,
    required this.conversation,
    required this.chosen,
    required this.preview,
    required this.onTap,
  });

  final Chats chats;
  final Conversation conversation;
  final bool chosen;
  final String preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    final c = conversation;
    final fresh = c.unread > 0;
    final draft = !chosen && chats.hasDraft(c.id);
    return ListTile(
      selected: chosen,
      selectedColor: wab.textColor,
      selectedTileColor: wab.accentColor.withValues(alpha: 0.18),
      leading: Sign(
        dot: c.isGroup ? null : chats.names[chats.otherOf(c)],
        group: c.isGroup,
        size: 40,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              chats.titleOf(c),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: fresh ? FontWeight.w600 : null),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            words.when(c.active, chats.now()),
            style: TextStyle(fontSize: 12, color: wab.mutedColor),
          ),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              draft ? '${words.draft}${chats.draftOf(c.id)}' : preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: draft ? null : wab.mutedColor),
            ),
          ),
          if (fresh)
            Semantics(
              label: words.unread(c.unread),
              excludeSemantics: true,
              child: Badge(label: Text(c.unread > 99 ? '99+' : '${c.unread}')),
            ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// A conversation that is not among those read: it is asked for by itself.
class _Finding extends StatefulWidget {
  const _Finding({
    super.key,
    required this.chats,
    required this.find,
    this.onBack,
  });

  final Chats chats;
  final Future<void> Function() find;
  final VoidCallback? onBack;

  @override
  State<_Finding> createState() => _FindingState();
}

class _FindingState extends State<_Finding> {
  BackendError? _trouble;

  @override
  void initState() {
    super.initState();
    unawaited(_find());
  }

  Future<void> _find() async {
    if (_trouble != null) setState(() => _trouble = null);
    try {
      // Found, it is among them, and the page shows it.
      await widget.find();
    } on BackendError catch (e) {
      if (mounted) setState(() => _trouble = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    return Column(
      children: [
        if (widget.onBack != null) _Bar(title: '', onBack: widget.onBack),
        Expanded(
          child: switch (_trouble) {
            null => const Center(child: CircularProgressIndicator()),
            BackendError(code: 'not_found') => Empty(
              icon: Icons.forum_outlined,
              title: words.notHere,
              body: words.notHereWhy,
            ),
            final trouble => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(words.why(trouble)),
                  TextButton(onPressed: _find, child: Text(words.tryAgain)),
                ],
              ),
            ),
          },
        ),
      ],
    );
  }
}

/// Before the first word to somebody: nothing is begun with them until the
/// person sends one, whoever brought them here.
class _Begin extends StatefulWidget {
  const _Begin({
    super.key,
    required this.chats,
    required this.dot,
    required this.onBegun,
    this.onBack,
  });

  final Chats chats;
  final String dot;
  final void Function(Conversation c) onBegun;
  final VoidCallback? onBack;

  @override
  State<_Begin> createState() => _BeginState();
}

class _BeginState extends State<_Begin> {
  bool _beginning = false;

  /// How often it could not be begun: each time there is a new field, which
  /// reads what was written.
  int _failed = 0;

  Chats get _chats => widget.chats;
  String get _draftKey => 'with/${widget.dot}';

  Future<void> _send(List<Block> blocks) async {
    if (_beginning) return;
    setState(() => _beginning = true);
    try {
      final c = await _chats.begin(widget.dot);
      _chats.talk(c).say(blocks);
      if (mounted) widget.onBegun(c);
    } on BackendError catch (e) {
      if (!mounted) return;
      // What was written is there again.
      final was = typed(blocks, (dot) => _chats.names.of(dot ?? ''));
      _chats.setDraft(_draftKey, Draft(was?.text ?? '', was?.called ?? []));
      setState(() {
        _beginning = false;
        _failed++;
      });
      tellTrouble(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    final dot = _chats.names[widget.dot];
    if (dot != null && dot.gone) {
      return Column(
        children: [
          if (widget.onBack != null) _Bar(title: '', onBack: widget.onBack),
          Expanded(
            child: Empty(
              icon: Icons.person_off_outlined,
              title: words.notHere,
              body: words.noSuchDot,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        _Bar(
          title: dot?.name ?? '',
          under: _whose(words, _chats.names, dot),
          sign: Sign(dot: dot, size: 32),
          onBack: widget.onBack,
        ),
        Expanded(
          child: _beginning
              ? const Center(child: CircularProgressIndicator())
              : Empty(
                  icon: Icons.chat_bubble_outline,
                  title: words.said,
                  body: words.write(dot?.name ?? ''),
                ),
        ),
        if (!_beginning)
          Composer(
            key: ValueKey(_failed),
            chats: _chats,
            draftKey: _draftKey,
            members: const [],
            to: dot?.name ?? '',
            onSend: (blocks) => unawaited(_send(blocks)),
          ),
      ],
    );
  }
}

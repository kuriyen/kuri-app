// Whom to talk to, and who is in a conversation.

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'chats.dart';
import 'names.dart';
import 'parts.dart';
import 'strings.dart';
import 'talk.dart';

/// The longest name of a group, in characters.
const maxGroupName = 100;

/// Whom the person picked, and what a group of them is called.
typedef Picked = ({List<Dot> dots, String name});

/// Asks for one to talk to, or for several, who then are a group; or, with
/// [into], for those to add to a conversation.
Future<Picked?> pickPeople(
  BuildContext context, {
  required Who who,
  required Names names,
  Set<String>? into,
}) => showDialog<Picked>(
  context: context,
  builder: (_) => _PickPeople(who: who, names: names, into: into),
);

class _PickPeople extends StatefulWidget {
  const _PickPeople({required this.who, required this.names, this.into});

  final Who who;
  final Names names;
  final Set<String>? into;

  @override
  State<_PickPeople> createState() => _PickPeopleState();
}

class _PickPeopleState extends State<_PickPeople> {
  final _query = TextEditingController();
  final _name = TextEditingController();
  final _picked = <String, Dot>{};
  List<Dot>? _found;
  String? _next;
  bool _more = false;
  BackendError? _trouble;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void dispose() {
    _query.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _find({String? cursor}) async {
    final mine = ++_asked;
    try {
      final page = await widget.who.reachable(_query.text, cursor: cursor);
      if (!mounted || mine != _asked) return;
      widget.names.note(page.dots);
      setState(() {
        _trouble = null;
        _found = [
          if (cursor != null) ...?_found,
          for (final dot in page.dots)
            if (!(widget.into?.contains(dot.id) ?? false)) dot,
        ];
        _next = page.next;
        _more = page.more;
      });
    } on BackendError catch (e) {
      if (mounted && mine == _asked) setState(() => _trouble = e);
    }
  }

  bool get _group => widget.into == null && _picked.length > 1;

  bool get _ready =>
      _picked.isNotEmpty && (!_group || _name.text.trim().isNotEmpty);

  void _done() => Navigator.pop(context, (
    dots: [..._picked.values],
    name: _group ? _name.text.trim() : '',
  ));

  @override
  Widget build(BuildContext context) {
    final words = ChatStrings.of(context);
    final wab = WabColors.of(context);
    final found = _found;
    return AlertDialog(
      title: Text(widget.into == null ? words.newTalk : words.add),
      contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: (_) => _find(),
                decoration: InputDecoration(
                  hintText: words.search,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: switch ((_trouble, found)) {
                (final trouble?, _) => _Note(
                  words.why(trouble),
                  action: TextButton(
                    onPressed: _find,
                    child: Text(words.tryAgain),
                  ),
                ),
                (_, null) => const Center(child: CircularProgressIndicator()),
                // Those there are may all be in it already.
                (_, []) when _next == null && _more => _Note(words.moreByName),
                (_, []) when _next == null => _Note(
                  _query.text.trim().isEmpty ? words.nobodyHere : words.nobody,
                ),
                (_, final found?) => Material(
                  type: MaterialType.transparency,
                  child: ListView(
                    children: [
                      for (final dot in found)
                        CheckboxListTile(
                          value: _picked.containsKey(dot.id),
                          onChanged: (on) => setState(
                            () => on ?? false
                                ? _picked[dot.id] = dot
                                : _picked.remove(dot.id),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 24,
                          ),
                          secondary: Sign(dot: dot),
                          title: Text(dot.name),
                          subtitle: dot.kind == DotKind.agent
                              ? Text(
                                  words.agentOf(
                                    dot.agentOf == null
                                        ? ''
                                        : widget.names.of(dot.agentOf!),
                                  ),
                                  style: TextStyle(color: wab.mutedColor),
                                )
                              : null,
                        ),
                      if (_next case final next?)
                        TextButton(
                          onPressed: () => _find(cursor: next),
                          child: Text(words.more),
                        )
                      else if (_more)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          child: Text(
                            words.moreByName,
                            style: TextStyle(color: wab.mutedColor),
                          ),
                        ),
                    ],
                  ),
                ),
              },
            ),
            if (_group)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: TextField(
                  controller: _name,
                  inputFormatters: [AtMost(maxGroupName)],
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _ready ? _done() : null,
                  decoration: InputDecoration(labelText: words.groupName),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(words.cancel),
        ),
        FilledButton(
          onPressed: _ready ? _done : null,
          child: Text(
            widget.into != null
                ? words.add
                : _group
                ? words.makeGroup
                : words.talk,
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          ?action,
        ],
      ),
    ),
  );
}

/// Who is in a conversation, and for a group, who joins and leaves it.
Future<void> showAbout(
  BuildContext context, {
  required Chats chats,
  required Talk talk,
  required Who who,
}) => showDialog<void>(
  context: context,
  builder: (_) => _About(chats: chats, talk: talk, who: who),
);

class _About extends StatelessWidget {
  const _About({required this.chats, required this.talk, required this.who});

  final Chats chats;
  final Talk talk;
  final Who who;

  Future<void> _try(BuildContext context, Future<void> Function() what) async {
    try {
      await what();
    } on BackendError catch (e) {
      if (context.mounted) tellTrouble(context, e);
    }
  }

  Future<void> _add(BuildContext context) async {
    final picked = await pickPeople(
      context,
      who: who,
      names: chats.names,
      into: {...talk.conversation.members},
    );
    if (picked == null || !context.mounted) return;
    await _try(context, () => talk.add([for (final d in picked.dots) d.id]));
  }

  Future<void> _leave(BuildContext context) async {
    final words = ChatStrings.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${words.leave}: ${talk.conversation.name}'),
        content: Text(words.leaveAsk),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(words.stay),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(words.leave),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    final navigator = Navigator.of(context);
    await _try(context, () async {
      await talk.remove([who.me!.id]);
      navigator.pop();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([talk, chats.names]),
    builder: (context, _) {
      final words = ChatStrings.of(context);
      final wab = WabColors.of(context);
      final c = talk.conversation;
      final keeps = c.keeper != null && chats.names.isMe(c.keeper!);
      return AlertDialog(
        title: Text(c.isGroup ? c.name : words.about),
        contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
        content: SizedBox(
          width: 400,
          child: Material(
            type: MaterialType.transparency,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (c.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(c.description),
                  ),
                for (final id in c.members)
                  Builder(
                    builder: (context) {
                      final dot = chats.names[id];
                      final name = dot?.name ?? '';
                      final notes = [
                        if (chats.names.isMe(id)) words.you,
                        if (dot?.kind == DotKind.agent)
                          words.agentOf(
                            dot!.agentOf == null
                                ? ''
                                : chats.names.of(dot.agentOf!),
                          ),
                        if (id == c.keeper) words.keeper,
                      ];
                      return ListTile(
                        contentPadding: const EdgeInsets.only(
                          left: 24,
                          right: 12,
                        ),
                        leading: Someone(
                          dot: id,
                          sign: true,
                          child: Sign(dot: dot),
                        ),
                        title: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Someone(dot: id, child: Text(name)),
                        ),
                        subtitle: notes.isEmpty
                            ? null
                            : Text(
                                notes.join(' · '),
                                style: TextStyle(color: wab.mutedColor),
                              ),
                        trailing: keeps && !chats.names.isMe(id)
                            ? IconButton(
                                tooltip: words.remove(name),
                                icon: const Icon(Icons.person_remove_outlined),
                                onPressed: () =>
                                    _try(context, () => talk.remove([id])),
                              )
                            : null,
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          if (c.isGroup) ...[
            TextButton(
              onPressed: () => _leave(context),
              child: Text(words.leave),
            ),
            TextButton(onPressed: () => _add(context), child: Text(words.add)),
          ],
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(words.close),
          ),
        ],
      );
    },
  );
}

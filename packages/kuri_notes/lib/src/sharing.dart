// Who has a note, and whom of the home it may be shared with.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'notes.dart';
import 'paper.dart';
import 'parts.dart';
import 'strings.dart';

Future<void> showSharing(
  BuildContext context, {
  required Notes notes,
  required Paper paper,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Sharing(notes: notes, paper: paper),
);

class _Sharing extends StatefulWidget {
  const _Sharing({required this.notes, required this.paper});

  final Notes notes;
  final Paper paper;

  @override
  State<_Sharing> createState() => _SharingState();
}

class _SharingState extends State<_Sharing> {
  /// Those one may share with; none until the service has said.
  List<Dot>? _others;
  BackendError? _trouble;

  /// With whom something is being done, and what came of it.
  final _busy = <String>{};
  final _says = <String, String>{};

  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    setState(() => _trouble = null);
    try {
      final people = await widget.notes.client.people();
      widget.notes.names.know(people);
      if (mounted) setState(() => _others = people.others);
    } on BackendError catch (e) {
      if (mounted) setState(() => _trouble = e);
    }
  }

  Future<void> _share(String dot, bool on) async {
    if (!_busy.add(dot)) return;
    setState(() => _says.remove(dot));
    final words = NoteStrings.of(context);
    try {
      await widget.paper.ask(on ? Change.share(dot) : Change.unshare(dot));
    } on BackendError catch (e) {
      // Why not is not to be guessed at: the service does not say.
      _says[dot] = e.code == 'unreachable' && !e.offline
          ? words.notWith(widget.notes.names.of(dot))
          : words.why(e);
    } finally {
      _busy.remove(dot);
      if (mounted) setState(() {});
    }
  }

  Widget _row(
    NoteStrings words,
    String id, {
    Widget? trailing,
    String? under,
    VoidCallback? onTap,
  }) {
    final names = widget.notes.names;
    final dot = names[id];
    final says = _says[id];
    final lines = [
      ?under,
      if (dot?.kind == DotKind.agent)
        words.agentOf(dot?.agentOf == null ? '' : names.of(dot!.agentOf!)),
    ].join(', ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      leading: Sign(dot: dot, size: 32),
      title: Text(names.isMe(id) ? words.you : dot?.name ?? ''),
      subtitle: lines.isEmpty && says == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (lines.isNotEmpty) Text(lines, style: small(context)),
                if (says != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      says,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
      trailing: trailing,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.paper, widget.notes.names]),
    builder: (context, _) {
      final words = NoteStrings.of(context);
      final names = widget.notes.names;
      final about = widget.paper.view?.about;
      if (about == null || widget.paper.gone) {
        return AlertDialog(
          title: Text(words.gone),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(words.close),
            ),
          ],
        );
      }
      final mine = names.isMe(about.owner) && !about.left;
      final have = about.shared.toSet();
      final others = mine
          ? [
              // Someone who has it may not be among those it can be shared
              // with now.
              for (final id in about.shared)
                if (!(_others ?? const []).any((dot) => dot.id == id)) id,
              for (final dot in _others ?? const <Dot>[]) dot.id,
            ]
          : about.shared;
      return AlertDialog(
        title: Text(mine ? words.share : words.whoHasIt),
        contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
        content: SizedBox(
          width: 440,
          child: Material(
            type: MaterialType.transparency,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (mine || about.left)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      about.left ? words.ownerLeft : words.shareWhy,
                      style: small(context),
                    ),
                  ),
                if (!mine) _row(words, about.owner, under: words.owner),
                for (final id in others)
                  if (mine)
                    MergeSemantics(
                      child: _row(
                        words,
                        id,
                        trailing: Switch(
                          value: have.contains(id),
                          onChanged: _busy.contains(id)
                              ? null
                              : (on) => _share(id, on),
                        ),
                        onTap: _busy.contains(id)
                            ? null
                            : () => _share(id, !have.contains(id)),
                      ),
                    )
                  else
                    _row(words, id),
                if (mine && _others == null)
                  _trouble == null
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : NotRead(
                          words.why(_trouble!),
                          tryAgain: words.tryAgain,
                          again: _ask,
                        ),
                if (mine && _others != null && others.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(words.nobodyHere, textAlign: TextAlign.center),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(words.close),
          ),
        ],
      );
    },
  );
}

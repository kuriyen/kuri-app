// What was removed from a place, and the way back for it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart' show Bar, Empty, small;

import 'api.dart';
import 'drive.dart';
import 'files.dart';
import 'parts.dart';
import 'strings.dart';

class TrashView extends StatefulWidget {
  const TrashView({
    super.key,
    required this.drive,
    required this.place,
    required this.onBack,
  });

  final Drive drive;
  final Place place;
  final VoidCallback onBack;

  @override
  State<TrashView> createState() => _TrashViewState();
}

class _TrashViewState extends State<TrashView> {
  List<Trashed> _items = const [];
  String? _next;
  bool _loaded = false;
  bool _loading = false;
  BackendError? _trouble;

  /// Those on their way back.
  final _returning = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _trouble = null;
    });
    try {
      final page = await widget.drive.client.trash(
        widget.place.id,
        after: more ? _next : null,
      );
      if (!mounted) return;
      setState(() {
        _items = [if (more) ..._items, ...page.items];
        _next = page.next;
        _loaded = true;
        _loading = false;
      });
    } on BackendError catch (e) {
      if (!mounted) return;
      setState(() {
        _trouble = e;
        _loading = false;
      });
    }
  }

  Future<void> _restore(Trashed what) async {
    setState(() => _returning.add(what.id));
    final teller = Teller.of(context);
    try {
      await widget.drive.restore(widget.place.id, what.id, what.path);
      teller.say(teller.words.backAgain(nameOf(what.path)));
      if (!mounted) return;
      setState(() {
        _items = [
          for (final t in _items)
            if (t.id != what.id) t,
        ];
      });
    } on BackendError catch (e) {
      teller.trouble(e);
    }
    if (mounted) setState(() => _returning.remove(what.id));
  }

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: widget.onBack,
          backTo: widget.place.name,
          title: Semantics(
            header: true,
            child: Text(
              '${words.trash} · ${widget.place.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        if (_items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Text(words.trashWhy, style: small(context)),
          ),
        Expanded(child: _body(context, words)),
      ],
    );
  }

  Widget _body(BuildContext context, DriveStrings words) {
    if (_trouble case final why? when _items.isEmpty) {
      return Trouble(why: why, again: () => unawaited(_read()));
    }
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty) {
      return Empty(
        icon: Icons.delete_outline,
        title: words.trashEmpty,
        body: words.trashEmptyWhy,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        children: [
          for (final t in _items)
            ListTile(
              key: ValueKey(t.id),
              contentPadding: const EdgeInsets.only(left: 20, right: 12),
              leading: Icon(
                t.dir ? Icons.folder_outlined : iconOfFile(nameOf(t.path)),
              ),
              title: Text(
                nameOf(t.path),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  if (!t.dir) sizeOf(t.size),
                  words.wasIn(
                    [
                      widget.place.name,
                      if (folderOf(t.path).isNotEmpty) folderOf(t.path),
                    ].join('/'),
                  ),
                  words.removedAt(DriveStrings.when(t.removed)),
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: small(context),
              ),
              trailing: TextButton(
                onPressed: _returning.contains(t.id)
                    ? null
                    : () => unawaited(_restore(t)),
                child: Text(words.restore),
              ),
            ),
          if (_trouble case final why?)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(words.why(why), textAlign: TextAlign.center),
            ),
          if (_next != null)
            Center(
              child: TextButton(
                onPressed: _loading ? null : () => unawaited(_read(more: true)),
                child: Text(words.earlier),
              ),
            ),
        ],
      ),
    );
  }
}

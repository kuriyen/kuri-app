// What a person does with a file or a folder, wherever they see it: each asks
// what it has to, and says how it went.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'drive.dart';
import 'parts.dart';
import 'strings.dart';

/// Something in a place, as it was seen when the person chose to do something
/// with it.
class Seen {
  const Seen(this.drive, this.place, this.path, this.item);

  final Drive drive;
  final Place place;
  final String path;
  final Item item;

  String get folder => folderOf(path);

  /// Shows how its folder is now.
  void readAgain() => unawaited(drive.read(drive.folder(place.id, folder)));

  void download() => unawaited(drive.transfers.fetch(place, path, item));

  /// Answers where it is then, or null if nothing came of it.
  Future<String?> rename(BuildContext context) => askName(
    context,
    title: DriveStrings.of(context).rename,
    label: DriveStrings.of(context).newName,
    action: DriveStrings.of(context).rename,
    name: item.name,
    // The ending says what a file is: it stays unless it is meant.
    chosen: item.dir ? null : item.name.lastIndexOf('.'),
    then: (name) async {
      if (name.trim() == item.name) return null;
      final now = await drive.rename(place.id, path, item, name);
      return within(folder, now.name);
    },
  );

  Future<String?> move(BuildContext context) async {
    final teller = Teller.of(context);
    final to = await showDialog<String>(
      context: context,
      builder: (_) => _Moving(this),
    );
    if (to == null) return null;
    try {
      final now = await drive.move(place.id, path, item, within(to, item.name));
      return within(to, now.name);
    } on BackendError catch (e) {
      teller.trouble(e, again: readAgain);
      return null;
    }
  }

  /// Without asking first: it can be put back, which is offered at once.
  Future<bool> remove(BuildContext context) async {
    final teller = Teller.of(context);
    final words = teller.words;
    try {
      final putBack = await drive.remove(place.id, path, item);
      teller.say(
        words.removed(item.name),
        action: words.undo,
        then: () async {
          try {
            await putBack();
            teller.say(words.backAgain(item.name));
          } on BackendError catch (e) {
            teller.trouble(e);
          }
        },
      );
      return true;
    } on BackendError catch (e) {
      teller.trouble(e, again: readAgain);
      return false;
    }
  }
}

Future<void> makeFolder(
  BuildContext context,
  Drive drive,
  Place place,
  String folder,
) => askName(
  context,
  title: DriveStrings.of(context).newFolder,
  label: DriveStrings.of(context).folderName,
  action: DriveStrings.of(context).make,
  then: (name) async => (await drive.makeFolder(place.id, folder, name)).name,
);

/// Asks for a name and does [then] with it. What that fails of is said beside
/// the name, which can be changed and tried again.
Future<String?> askName(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  required Future<String?> Function(String name) then,
  String name = '',
  int? chosen,
}) => showDialog<String>(
  context: context,
  builder: (_) => _Naming(
    title: title,
    label: label,
    action: action,
    then: then,
    name: name,
    chosen: chosen == null || chosen <= 0 ? name.length : chosen,
  ),
);

class _Naming extends StatefulWidget {
  const _Naming({
    required this.title,
    required this.label,
    required this.action,
    required this.then,
    required this.name,
    required this.chosen,
  });

  final String title;
  final String label;
  final String action;
  final Future<String?> Function(String name) then;
  final String name;

  /// How many of its letters what is typed takes the place of.
  final int chosen;

  @override
  State<_Naming> createState() => _NamingState();
}

class _NamingState extends State<_Naming> {
  late final _name = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.name,
      selection: TextSelection(baseOffset: 0, extentOffset: widget.chosen),
    ),
  );
  bool _busy = false;
  BackendError? _trouble;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _do() async {
    if (_busy || _name.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _trouble = null;
    });
    try {
      final named = await widget.then(_name.text);
      if (mounted) Navigator.of(context).pop(named);
    } on BackendError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _trouble = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _name,
          autofocus: true,
          enabled: !_busy,
          decoration: InputDecoration(
            labelText: widget.label,
            errorText: switch (_trouble) {
              null => null,
              final e => words.why(e),
            },
            errorMaxLines: 5,
          ),
          onSubmitted: (_) => unawaited(_do()),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(words.cancel),
        ),
        ListenableBuilder(
          listenable: _name,
          builder: (context, _) => FilledButton(
            onPressed: _busy || _name.text.trim().isEmpty ? null : _do,
            child: Text(widget.action),
          ),
        ),
      ],
    );
  }
}

/// Where to move something: the folders of its place, one at a time.
class _Moving extends StatefulWidget {
  const _Moving(this.what);
  final Seen what;

  @override
  State<_Moving> createState() => _MovingState();
}

class _MovingState extends State<_Moving> {
  Drive get _drive => widget.what.drive;
  Place get _place => widget.what.place;
  late String _at = widget.what.folder;

  @override
  void initState() {
    super.initState();
    _drive.come(_drive.folder(_place.id, _at));
  }

  void _go(String folder) {
    setState(() => _at = folder);
    _drive.come(_drive.folder(_place.id, folder));
  }

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    final what = widget.what;
    return AlertDialog(
      title: Text(
        words.moveTo(what.item.name),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 400,
        height: 360,
        child: ListenableBuilder(
          listenable: _drive,
          builder: (context, _) {
            final l = _drive.folder(_place.id, _at);
            final folders = [
              for (final e in _drive.inOrder(l))
                if (e.dir && !e.link && within(_at, e.name) != what.path) e,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: _at.isEmpty
                          ? null
                          : words.up(_nameIn(folderOf(_at))),
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: _at.isEmpty ? null : () => _go(folderOf(_at)),
                    ),
                    Expanded(
                      child: Text(
                        _nameIn(_at),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                Divider(height: 1, color: WabColors.of(context).lineColor),
                Expanded(
                  child: switch (l) {
                    Listing(trouble: final why?) => Trouble(
                      why: why,
                      again: () => unawaited(_drive.read(l)),
                    ),
                    Listing(loaded: false) => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    // A dialog's own ground is not what a tile's ink is on.
                    _ => Material(
                      type: MaterialType.transparency,
                      child: ListView.builder(
                        itemCount: folders.length,
                        itemBuilder: (context, i) => ListTile(
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(
                            folders[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _go(within(_at, folders[i].name)),
                        ),
                      ),
                    ),
                  },
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(words.cancel),
        ),
        FilledButton(
          onPressed: _at == what.folder
              ? null
              : () => Navigator.of(context).pop(_at),
          child: Text(words.moveHere),
        ),
      ],
    );
  }

  String _nameIn(String folder) =>
      folder.isEmpty ? _place.name : nameOf(folder);
}

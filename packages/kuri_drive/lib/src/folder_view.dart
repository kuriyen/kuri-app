// A folder: what is in it, and what can be done there.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart' show Bar, Empty, small;
import 'package:wabisabi/theme/wab_colors.dart';

import 'acts.dart';
import 'api.dart';
import 'drive.dart';
import 'files.dart';
import 'order.dart';
import 'parts.dart';
import 'strings.dart';

/// From this width on, a row has columns.
const _columnsFrom = 560.0;

class FolderView extends StatefulWidget {
  const FolderView({
    super.key,
    required this.drive,
    required this.place,
    required this.path,
    required this.toFolder,
    required this.toFile,
    required this.toTrash,
    required this.toStart,
    this.chosen,
    this.back,
  });

  final Drive drive;
  final Place place;
  final String path;
  final void Function(String path) toFolder;
  final void Function(String path) toFile;
  final VoidCallback toTrash;
  final VoidCallback toStart;

  /// The file that is open beside it.
  final String? chosen;

  /// Up from here, where the way there is an arrow and not the names above.
  final VoidCallback? back;

  @override
  State<FolderView> createState() => _FolderViewState();
}

class _FolderViewState extends State<FolderView> {
  Drive get _drive => widget.drive;
  Place get _place => widget.place;
  Listing get _folder => _drive.folder(_place.id, widget.path);

  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _drive.host.seen.addListener(_look);
    _look();
  }

  @override
  void didUpdateWidget(FolderView old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path && old.place.id == widget.place.id) return;
    _look();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _drive.host.seen.removeListener(_look);
    _scroll.dispose();
    super.dispose();
  }

  /// Others may have changed it since it was last before the person.
  void _look() {
    if (_drive.host.seen.value) scheduleMicrotask(() => _drive.come(_folder));
  }

  Future<void> _send() async {
    final (place, path) = (_place, widget.path);
    final files = await _drive.host.pickFiles();
    _drive.transfers.send(place, path, files);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _drive,
    builder: (context, _) {
      final words = DriveStrings.of(context);
      final l = _folder;
      return LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= _columnsFrom;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Bar(
                back: widget.back,
                backTo: switch (widget.path) {
                  '' => words.toStart,
                  final path => words.up(_named(folderOf(path))),
                },
                title: widget.back == null ? _way(context) : _name(context),
                actions: _actions(context, columns),
              ),
              if (!_place.write) _Note(words.readOnly),
              if (l.cut) _Note(words.cut(Drive.most)),
              if (l.trouble != null && l.loaded) _Note(words.why(l.trouble!)),
              Expanded(child: _body(context, l, columns)),
            ],
          );
        },
      );
    },
  );

  String _named(String path) => path.isEmpty ? _place.name : nameOf(path);

  Widget _name(BuildContext context) => Semantics(
    header: true,
    child: Text(
      _named(widget.path),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleMedium,
    ),
  );

  /// The names from the place down to here, each a way back to it.
  Widget _way(BuildContext context) {
    final names = widget.path.isEmpty ? const [] : widget.path.split('/');
    final above = [
      for (var i = 0; i < names.length; i++) names.sublist(0, i).join('/'),
    ];
    final style = Theme.of(context).textTheme.titleMedium;
    final muted = WabColors.of(context).mutedColor;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // The end of a long way is where the person is; a short one begins
        // where every other title does.
        reverse: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(
            children: [
              for (final path in above) ...[
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: muted,
                    textStyle: style,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => widget.toFolder(path),
                  child: Text(_named(path)),
                ),
                ExcludeSemantics(
                  child: Icon(Icons.chevron_right, size: 18, color: muted),
                ),
              ],
              Padding(
                padding: EdgeInsets.only(left: above.isEmpty ? 0 : 6),
                child: Semantics(
                  header: true,
                  child: Text(_named(widget.path), style: style),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context, bool columns) {
    final words = DriveStrings.of(context);
    void make() => unawaited(makeFolder(context, _drive, _place, widget.path));
    void again() => unawaited(_drive.read(_folder));
    final write = _place.write;
    return [
      if (write)
        IconButton(
          tooltip: words.sendFiles,
          icon: const Icon(Icons.upload_file_outlined),
          onPressed: _send,
        ),
      if (write && columns) ...[
        IconButton(
          tooltip: words.newFolder,
          icon: const Icon(Icons.create_new_folder_outlined),
          onPressed: make,
        ),
        IconButton(
          tooltip: words.trash,
          icon: const Icon(Icons.delete_outline),
          onPressed: widget.toTrash,
        ),
      ],
      if (columns)
        IconButton(
          tooltip: words.readAgain,
          icon: const Icon(Icons.refresh),
          onPressed: again,
        ),
      PopupMenuButton<VoidCallback>(
        tooltip: columns ? words.order : words.more(_named(widget.path)),
        icon: Icon(columns ? Icons.sort : Icons.more_vert),
        onSelected: (act) => act(),
        itemBuilder: (_) => [
          if (!columns) ...[
            if (write) ...[
              PopupMenuItem(value: make, child: Text(words.newFolder)),
              PopupMenuItem(value: widget.toTrash, child: Text(words.trash)),
            ],
            PopupMenuItem(value: again, child: Text(words.readAgain)),
            const PopupMenuDivider(),
          ],
          for (final by in SortBy.values)
            CheckedPopupMenuItem(
              value: () => _drive.sort(by, down: by != SortBy.name),
              checked: _drive.by == by,
              child: Text(switch (by) {
                SortBy.name => words.byName,
                SortBy.modified => words.byModified,
                SortBy.size => words.bySize,
              }),
            ),
          CheckedPopupMenuItem(
            value: () => _drive.sort(_drive.by, down: !_drive.down),
            checked: _drive.down != (_drive.by != SortBy.name),
            child: Text(words.reversed),
          ),
        ],
      ),
    ];
  }

  Widget _body(BuildContext context, Listing l, bool columns) {
    final words = DriveStrings.of(context);
    if (!l.loaded) {
      return switch (l.trouble) {
        null => const Center(child: CircularProgressIndicator()),
        BackendError(code: 'not_found') => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Empty(
                icon: Icons.folder_off_outlined,
                title: words.notHere,
                body: words.notHereWhy,
              ),
              TextButton(onPressed: widget.toStart, child: Text(words.toStart)),
            ],
          ),
        ),
        final why => Trouble(why: why, again: () => unawaited(_drive.read(l))),
      };
    }
    final items = _drive.inOrder(l);
    if (items.isEmpty) {
      return l.loading && l.trouble == null
          ? const Center(child: CircularProgressIndicator())
          : Empty(
              icon: Icons.folder_open_outlined,
              title: words.empty,
              body: _place.write ? words.emptyWrite : words.emptyRead,
            );
    }
    return Material(
      type: MaterialType.transparency,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: items.length,
        // All are as high as one: a folder may hold thousands.
        prototypeItem: _Row(
          seen: Seen(_drive, _place, 'x', items.first),
          columns: columns,
        ),
        // A row that moves stays the same one: what is chosen in a menu that
        // is open belongs to it, and is lost with it.
        findChildIndexCallback: (key) {
          final i = items.indexWhere((e) => ValueKey(e.name) == key);
          return i < 0 ? null : i;
        },
        itemBuilder: (context, i) {
          final path = within(widget.path, items[i].name);
          return _Row(
            key: ValueKey(items[i].name),
            seen: Seen(_drive, _place, path, items[i]),
            columns: columns,
            chosen: path == widget.chosen,
            onTap: () => (items[i].dir ? widget.toFolder : widget.toFile)(path),
          );
        },
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
    child: Text(text, style: small(context)),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.seen,
    required this.columns,
    this.chosen = false,
    this.onTap,
  });

  final Seen seen;
  final bool columns;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    final wab = WabColors.of(context);
    final item = seen.item;
    final when = DriveStrings.when(item.modified);
    final size = item.dir ? '' : sizeOf(item.size);
    final note = item.link
        ? words.link
        : item.bad
        ? words.badName
        : null;
    final quiet = small(context);
    Widget cell(String text, double width) => SizedBox(
      width: MediaQuery.textScalerOf(context).scale(width),
      child: Text(
        text,
        style: quiet,
        textAlign: TextAlign.end,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final row = Row(
      children: [
        Expanded(
          child: Semantics(
            // What is under a name is said of a folder too.
            hint: item.dir && !item.link ? words.folder : null,
            child: ListTile(
              selected: chosen,
              selectedColor: wab.textColor,
              contentPadding: const EdgeInsets.only(left: 20, right: 8),
              leading: Icon(iconOf(item)),
              title: Text.rich(
                TextSpan(
                  text: item.name,
                  children: [
                    // Every row is as high as the others.
                    if (columns && note != null)
                      TextSpan(text: '   $note', style: quiet),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: columns
                  ? null
                  : Text(
                      note ?? (item.dir ? when : '$size · $when'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quiet,
                    ),
              trailing: columns && !item.link
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [cell(size, 72), cell(when, 132)],
                    )
                  : null,
              onTap: item.opens ? onTap : null,
            ),
          ),
        ),
        SizedBox(
          width: 48,
          child: item.opens && (seen.place.write && item.changes || !item.dir)
              ? ItemMenu(seen: seen)
              : null,
        ),
      ],
    );
    return chosen
        ? Ink(color: wab.accentColor.withValues(alpha: 0.18), child: row)
        : row;
  }
}

/// What can be done with one thing in a folder.
class ItemMenu extends StatelessWidget {
  const ItemMenu({super.key, required this.seen});
  final Seen seen;

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    final changes = seen.place.write && seen.item.changes;
    return PopupMenuButton<VoidCallback>(
      tooltip: words.more(seen.item.name),
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: (act) => act(),
      itemBuilder: (_) => [
        if (!seen.item.dir)
          PopupMenuItem(value: seen.download, child: Text(words.download)),
        if (changes) ...[
          PopupMenuItem(
            value: () => unawaited(seen.rename(context)),
            child: Text(words.rename),
          ),
          PopupMenuItem(
            value: () => unawaited(seen.move(context)),
            child: Text(words.move),
          ),
          PopupMenuItem(
            value: () => unawaited(seen.remove(context)),
            child: Text(words.remove),
          ),
        ],
      ],
    );
  }
}

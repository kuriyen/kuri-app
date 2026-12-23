// A file: what it is, what is in it if that can be shown, and what can be
// done with it.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart' show Bar, Empty, small;
import 'package:wabisabi/theme/wab_colors.dart';
import 'package:wabisabi/theme/wab_theme.dart' show kWabHansMonoFallback;

import 'acts.dart';
import 'api.dart';
import 'drive.dart';
import 'files.dart';
import 'parts.dart';
import 'strings.dart';
import 'transfers.dart';

class FileView extends StatefulWidget {
  const FileView({
    super.key,
    required this.drive,
    required this.place,
    required this.path,
    required this.onClose,
    required this.closes,
    required this.toFolder,
    required this.toFile,
  });

  final Drive drive;
  final Place place;
  final String path;
  final VoidCallback onClose;

  /// Whether it stands beside its folder, and is closed, or in its place, and
  /// is left.
  final bool closes;

  /// To a folder in place of this, which is not a file, or not here any more.
  final void Function(String path) toFolder;
  final void Function(String path) toFile;

  @override
  State<FileView> createState() => _FileViewState();
}

class _FileViewState extends State<FileView> {
  Drive get _drive => widget.drive;

  /// As the folder listed it, until it is known how it is now.
  late Item? _item = _listed;
  BackendError? _trouble;
  int _turn = 0;

  Item? get _listed => _drive
      .folder(widget.place.id, folderOf(widget.path))
      .entries
      .where((e) => e.name == nameOf(widget.path) && !e.dir)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _drive.addListener(_follow);
    unawaited(_read());
  }

  @override
  void didUpdateWidget(FileView old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path && old.place.id == widget.place.id) return;
    _item = _listed;
    unawaited(_read());
  }

  @override
  void dispose() {
    _drive.removeListener(_follow);
    super.dispose();
  }

  /// It was listed anew: sent again by this page, or changed elsewhere.
  void _follow() {
    final listed = _listed;
    if (listed != null && listed.tag != _item?.tag) {
      setState(() => _item = listed);
    }
  }

  Future<void> _read() async {
    final turn = ++_turn;
    _trouble = null;
    try {
      final now = await _drive.client.stat(widget.place.id, widget.path);
      if (!mounted || turn != _turn) return;
      if (now.dir) return widget.toFolder(widget.path);
      setState(() => _item = now);
    } on BackendError catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        _trouble = e;
        if (e.code == 'not_found') _item = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    final item = _item;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: widget.closes ? null : widget.onClose,
          backTo: words.toFolder,
          title: Semantics(
            header: true,
            child: Text(
              nameOf(widget.path),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          actions: [
            if (widget.closes)
              IconButton(
                tooltip: words.close,
                icon: const Icon(Icons.close),
                onPressed: widget.onClose,
              ),
          ],
        ),
        Expanded(
          child: switch ((item, _trouble)) {
            (null, null) => const Center(child: CircularProgressIndicator()),
            (null, BackendError(code: 'not_found')) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Empty(
                    icon: Icons.insert_drive_file_outlined,
                    title: words.notHere,
                    body: words.notHereWhy,
                  ),
                  TextButton(
                    onPressed: () => widget.toFolder(folderOf(widget.path)),
                    child: Text(words.toFolder),
                  ),
                ],
              ),
            ),
            (null, final why?) => Trouble(
              why: why,
              again: () {
                setState(() => _trouble = null);
                unawaited(_read());
              },
            ),
            (final item?, _) => _about(context, item),
          },
        ),
      ],
    );
  }

  Widget _about(BuildContext context, Item item) {
    final words = DriveStrings.of(context);
    final seen = Seen(_drive, widget.place, widget.path, item);
    final changes = widget.place.write && item.changes;
    final folder = folderOf(widget.path);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _Preview(
          // Another content is another picture.
          key: ValueKey((widget.path, item.tag)),
          seen: seen,
        ),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (item.opens)
                FilledButton.icon(
                  icon: const Icon(Icons.download, size: 18),
                  label: Text(words.download),
                  onPressed: seen.download,
                ),
              if (changes) ...[
                OutlinedButton(
                  onPressed: () async {
                    final now = await seen.rename(context);
                    if (now != null && mounted) widget.toFile(now);
                  },
                  child: Text(words.rename),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final now = await seen.move(context);
                    if (now != null && mounted) widget.toFile(now);
                  },
                  child: Text(words.move),
                ),
                OutlinedButton(
                  onPressed: () async {
                    if (await seen.remove(context) && mounted) {
                      widget.onClose();
                    }
                  },
                  child: Text(words.remove),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        _Fact(words.size, sizeOf(item.size)),
        _Fact(words.modified, DriveStrings.when(item.modified)),
        _Fact(
          words.where,
          [
            widget.place.name,
            if (folder.isNotEmpty) ...folder.split('/'),
          ].join(' / '),
        ),
        if (item.link || item.bad)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              item.link ? words.link : words.badNameWhy,
              style: small(context),
            ),
          ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.name, this.says);
  final String name;
  final String says;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(80),
            child: Text(name, style: small(context)),
          ),
          Expanded(child: Text(says)),
        ],
      ),
    ),
  );
}

/// A picture, or the first of the words; for the rest, its sign.
class _Preview extends StatefulWidget {
  const _Preview({super.key, required this.seen});
  final Seen seen;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  /// What is read for a look without being asked to.
  static const _light = 4 << 20;

  /// The most that is read for one at all.
  static const _heavy = 48 << 20;

  /// How much of a text is shown.
  static const _words = 64 << 10;

  Item get _item => widget.seen.item;
  bool get _drawn => _item.opens && isDrawn(_item.name);
  bool get _read => _item.opens && kindOf(_item.name) == FileKind.words;

  Fetch? _fetch;
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_read || _drawn && _item.size <= _light) unawaited(_look());
  }

  @override
  void dispose() {
    _fetch?.cancel();
    super.dispose();
  }

  Future<void> _look() async {
    final seen = widget.seen;
    final fetch = _fetch = Fetch(
      seen.drive.client,
      seen.place.id,
      seen.path,
      _item,
    );
    try {
      final bytes = await (_read ? fetch.first(_words) : fetch.whole());
      if (mounted) setState(() => _bytes = bytes);
    } on BackendError {
      // Its download says why, to whoever wants the file.
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    if (_failed) return _sign(context, words.cannotDraw);
    final bytes = _bytes;
    if (bytes == null) {
      if (_fetch != null) {
        return _coming;
      }
      return _sign(
        context,
        null,
        ask: _drawn && _item.size <= _heavy
            ? () => setState(() => unawaited(_look()))
            : null,
      );
    }
    return _read ? _text(context, bytes) : _picture(context, bytes);
  }

  static const _coming = SizedBox(
    height: 160,
    child: Center(child: CircularProgressIndicator()),
  );

  Widget _picture(BuildContext context, Uint8List bytes) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 420),
    child: Image(
      // No larger than it is shown: a photo is many times that.
      image: ResizeImage(
        MemoryImage(bytes),
        width: 1600,
        height: 1600,
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.contain,
      semanticLabel: _item.name,
      frameBuilder: (_, picture, frame, _) => frame == null ? _coming : picture,
      errorBuilder: (context, _, _) =>
          _sign(context, DriveStrings.of(context).cannotDraw),
    ),
  );

  Widget _text(BuildContext context, Uint8List bytes) {
    // No text has a zero in it.
    if (bytes.contains(0)) {
      return _sign(context, DriveStrings.of(context).cannotDraw);
    }
    final wab = WabColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 420),
          decoration: BoxDecoration(
            color: wab.lineColor.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(6),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            // Not a SelectableText, which is a field to a screen reader, and
            // in a browser an empty one.
            child: SelectionArea(
              child: Text(
                utf8.decode(bytes, allowMalformed: true),
                style: TextStyle(
                  fontFamily: kWabHansMonoFallback.first,
                  fontFamilyFallback: kWabHansMonoFallback,
                  fontSize: 13,
                  height: 1.45,
                  color: wab.textColor,
                ),
              ),
            ),
          ),
        ),
        if (bytes.length < _item.size)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              DriveStrings.of(context).firstPart,
              style: small(context),
            ),
          ),
      ],
    );
  }

  Widget _sign(BuildContext context, String? says, {VoidCallback? ask}) =>
      SizedBox(
        height: 160,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              iconOf(_item),
              size: 56,
              color: WabColors.of(context).mutedColor,
            ),
            if (says != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(says, style: small(context)),
              ),
            if (ask != null)
              TextButton(
                onPressed: ask,
                child: Text(DriveStrings.of(context).show(sizeOf(_item.size))),
              ),
          ],
        ),
      );
}

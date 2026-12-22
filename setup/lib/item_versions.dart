// The versions of a mod, a patch or a list, as its owner chooses between
// them: the shelf shows and delivers the one in use.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_home/format.dart';
import 'package:pub_shelf/shelf.dart';
import 'package:pub_shelf/shelf_view.dart' show Notice;
import 'package:wabisabi/theme/typography.dart' show kWabMonoFamily;
import 'package:wabisabi/theme/wab_colors.dart';

import 'versions.dart';
import 'words.dart';

class ItemVersions extends StatefulWidget {
  const ItemVersions({super.key, required this.shelf, required this.item});

  final Shelf shelf;
  final Item item;

  @override
  State<ItemVersions> createState() => _ItemVersionsState();
}

class _ItemVersionsState extends State<ItemVersions>
    with AutomaticKeepAliveClientMixin {
  late final Versions _versions;

  bool _open = false;

  /// What the shelf had published when the versions were read.
  int _published = 0;

  /// Why the shelf could not follow a move, if it could not.
  String? _behind;

  /// A move can be taken back after scrolling away from it.
  @override
  bool get wantKeepAlive => _open;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _versions = Versions(widget.shelf.depot, item.kind, item.name)
      ..addListener(_follow);
  }

  @override
  void didUpdateWidget(ItemVersions old) {
    super.didUpdateWidget(old);
    if (_open && widget.shelf.published != _published) _read();
  }

  @override
  void dispose() {
    _versions.dispose();
    super.dispose();
  }

  void _read() {
    _published = widget.shelf.published;
    unawaited(_versions.load());
  }

  /// The shelf shows a name at the version in use: it follows a move.
  Future<void> _follow() async {
    final inUse = _versions.inUse, item = widget.item;
    final followed = item.channels['stable'] == inUse && item.version == inUse;
    if (inUse == null || followed) return;
    try {
      await widget.shelf.again(item);
      _behind = null;
    } catch (e) {
      _behind = inWords(e);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ExpansionTile(
      title: const Text('Versions'),
      subtitle: const Text('Which one is in use, and going back'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      shape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      onExpansionChanged: (open) {
        _open = open;
        updateKeepAlive();
        if (open) _read();
      },
      children: [ListenableBuilder(listenable: _versions, builder: _list)],
    );
  }

  Widget _list(BuildContext context, Widget? _) {
    final v = _versions;
    if (!v.loaded && v.trouble == null) return const LinearProgressIndicator();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final why in [v.trouble, v.refused, _behind])
          if (why != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Notice(text: why, error: true),
            ),
        if (v.moved case final moved?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _apart([
              Text('${moved.to} is in use now.'),
              TextButton(
                onPressed: v.moving ? null : v.takeBack,
                child: Text('Go back to ${moved.from}'),
              ),
            ]),
          ),
        if (v.loaded && v.inUse == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'None was chosen yet, so the last one published is in use.',
            ),
          ),
        for (final entry in v.all)
          if (entry.heldFor == null)
            _row(context, entry.version, entry.published),
      ],
    );
  }

  /// What is said and what can be done about it, at either end of a line, or
  /// under each other where a line does not hold both.
  static Widget _apart(List<Widget> both) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    children: both,
  );

  Widget _row(BuildContext context, String version, DateTime published) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(
      color: WabColors.of(context).mutedColor,
    );
    final inUse = version == _versions.inUse;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: _apart([
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              version,
              style: text.bodyMedium?.copyWith(fontFamily: kWabMonoFamily),
            ),
            Text(when(published), style: muted),
          ],
        ),
        if (inUse)
          Text('In use', style: muted)
        else
          TextButton(
            onPressed: _versions.moving ? null : () => _versions.use(version),
            child: Text(
              _versions.isEarlier(version)
                  ? 'Go back to $version'
                  : 'Use $version',
            ),
          ),
      ]),
    );
  }
}

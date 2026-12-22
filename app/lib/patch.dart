// The patch tab: the depot's shelf (package:pub_shelf), with this page's
// download of an app's files.

import 'package:flutter/material.dart';
import 'package:pub_shelf/shelf.dart';
import 'package:pub_shelf/shelf_view.dart';

import 'download.dart';
import 'download_view.dart';

export 'package:pub_shelf/shelf_view.dart' hide ShelfHooks, ShelfView;

typedef PatchHooks = ShelfHooks;

class PatchTab extends StatelessWidget {
  const PatchTab({
    super.key,
    required this.shelf,
    required this.hooks,
    this.downloads,
  });

  final Shelf shelf;
  final PatchHooks hooks;

  /// Where an app's files are downloaded to this device; with none, an
  /// app offers no download.
  final Downloads? downloads;

  @override
  Widget build(BuildContext context) => ShelfView(
    shelf: shelf,
    hooks: hooks,
    more: (item) => switch (downloads) {
      final downloads? when offersDownload(item.manifest) => AppFiles(
        manifest: item.manifest,
        downloads: downloads,
        depot: shelf.depot,
      ),
      _ => null,
    },
  );
}

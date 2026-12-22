// The apps of the home: the list the shell is given. Adding one is adding an
// entry here. The three so far are drawn in this program and speak to the
// home through its [Front]; each becomes a package of its own, which is
// given all it needs by the shell.

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'browse.dart';
import 'front.dart';
import 'library.dart';
import 'library_view.dart';
import 'patch.dart';
import 'shelf.dart';

/// [library] is the library's model; with none, there is no such app.
List<Entry> homeApps(
  Front front, {
  required Library Function()? library,
  required Shelf Function() shelf,
  required PatchHooks hooks,
}) => [
  if (library != null)
    KuriApp(
      id: 'library',
      names: const {'en': 'Library'},
      icon: Icons.auto_stories_outlined,
      contracts: const {'pub-library/1'},
      start: (_) => _Page(() {
        final model = library();
        return (_) => LibraryTab(library: model);
      }),
    ),
  KuriApp(
    id: 'patch',
    names: const {'en': 'Patch'},
    icon: Icons.extension_outlined,
    contracts: const {'pub/1'},
    outside: const {
      'https://api.nexusmods.com',
      'https://staticdelivery.nexusmods.com',
    },
    start: (_) => _Page(() {
      final model = shelf();
      return (_) =>
          PatchTab(shelf: model, hooks: hooks, downloads: front.downloads);
    }),
  ),
  KuriApp(
    id: 'depot',
    names: const {'en': 'Depot'},
    icon: Icons.inventory_2_outlined,
    contracts: const {'pub/1'},
    start: (_) => _Page(
      () =>
          (_) => Browse(front: front),
    ),
  ),
];

/// An app that is a page and nothing more, made when it is first shown.
class _Page extends Running {
  _Page(this._make);
  final WidgetBuilder Function() _make;
  late final WidgetBuilder _page = _make();

  @override
  Widget page(BuildContext context) => _page(context);
}

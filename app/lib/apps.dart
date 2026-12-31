// The apps of the home: the list the shell is given. Adding one is adding an
// entry here. An app is a package that is given all it needs by the shell;
// two are still drawn in this program and speak to the home through its
// [Front].

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'browse.dart';
import 'front.dart';
import 'patch.dart';
import 'shelf.dart';

/// [packages] are the apps that come as packages, listed first.
List<Entry> homeApps(
  Front front, {
  required List<Entry> packages,
  required Shelf Function() shelf,
  required PatchHooks hooks,
}) => [
  ...packages,
  KuriApp(
    id: 'patch',
    names: const {'en': 'Patch', 'zh': '补丁'},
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
    names: const {'en': 'Depot', 'zh': '仓库'},
    icon: Icons.inventory_2_outlined,
    contracts: const {'pub/1'},
    start: (_) => _Page(() {
      front.showSpace().ignore();
      return (_) => Browse(front: front);
    }),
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

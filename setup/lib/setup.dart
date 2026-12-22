// What the setup page holds, apart from how it is drawn: the home's apps,
// each with its versions, the one shown, and the shelf of everything else.

import 'dart:async';

import 'package:kuri_home/backend.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:pub_shelf/browser.dart';
import 'package:pub_shelf/nexus.dart';
import 'package:pub_shelf/shelf.dart';

import 'look.dart';
import 'tinker.dart';
import 'versions.dart';
import 'words.dart';

class Setup extends PairedPage {
  /// `asked` is what the page was opened for, as `kind/name`.
  Setup({this.asked, this.fetch = fetchText, this.openKeys = NexusKey.open});

  final String? asked;

  /// How Nexus is asked, and where the person's key to it is kept.
  final Fetch fetch;
  final Future<NexusKey> Function() openKeys;

  /// The person's assistant, and the way to look at a candidate.
  late final tinker = HomeTinker(
    () => connection.reach(tinkerApp),
    onEnded: () => unawaited(refresh()),
  );
  late final previewer = Previewer(connection.reach);

  /// The home's services, for a page that knows no other way to them.
  late final backend = LinkBackend((service) => connection.reach(service));

  /// The depot's mods, patches and lists: whatever is no app.
  late final shelf = Shelf(
    connection.depot,
    fetch: fetch,
    openKeys: openKeys,
    shows: (kind) => !_isApp(kind),
  );

  /// What the page was opened for, where that is on the shelf: its kind and
  /// its name.
  (String, String)? get askedOnShelf => switch (asked?.split('/')) {
    [final kind, final name] when !_isApp(kind) => (kind, name),
    _ => null,
  };

  /// The home's apps: names of kind `app`, or of `app.` and a second part.
  List<Versions> apps = const [];

  /// The one shown; null where there is none.
  Versions? shown;

  /// Whether the person of this page may not set the home up.
  bool notAnOwner = false;

  /// Why the apps could not be read, if they could not.
  String? trouble;

  static bool _isApp(String kind) => kind == 'app' || kind.startsWith('app.');

  /// This page decides what runs at home. Where a link could move it, a
  /// person could be led to decide things in a home that is not theirs.
  @override
  bool get movesByLink => false;

  @override
  Future<void> connected() => refresh();

  Future<void>? _refreshing;

  /// Reads everything again, once however many ask while it does.
  Future<void> refresh() =>
      _refreshing ??= _load().whenComplete(() => _refreshing = null);

  /// Reads which apps there are, and the versions of each: the one shown
  /// first, and then the others, for what waits in them.
  Future<void> _load() async {
    try {
      final depot = connection.depot;
      final now = <Versions>[];
      for (final kind in await depot.kinds()) {
        if (!_isApp(kind.kind)) continue;
        String? after;
        do {
          final page = await depot.list(kind.kind, after: after);
          for (final app in page.items) {
            now.add(
              _known(kind.kind, app.name) ??
                  (Versions(depot, kind.kind, app.name)
                    ..addListener(notifyListeners)),
            );
          }
          after = page.next;
        } while (after != null);
      }
      for (final gone in apps) {
        if (!now.contains(gone)) gone.dispose();
      }
      apps = now;
      if (!apps.contains(shown)) {
        shown =
            apps.where((a) => '${a.kind}/${a.name}' == asked).firstOrNull ??
            apps.firstOrNull;
      }
      notAnOwner = false;
      trouble = null;
    } catch (e) {
      notAnOwner = isRefusal(e);
      trouble = inWords(e);
    }
    notifyListeners();
    await shown?.load();
    for (final app in apps) {
      if (app != shown) await app.load();
    }
  }

  Versions? _known(String kind, String name) =>
      apps.where((a) => a.kind == kind && a.name == name).firstOrNull;

  void show(Versions app) {
    shown = app;
    notifyListeners();
  }
}

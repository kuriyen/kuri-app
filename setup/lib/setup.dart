// What the setup page holds, apart from how it is drawn: the home's apps,
// each with its versions, the one shown, and the shelf of everything else.

import 'dart:async';

import 'package:kuri_home/backend.dart';
import 'package:kuri_home/home.dart' show Connection;
import 'package:kuri_home/home_app.dart' show DepotFault;
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_household/kuri_household.dart' show Household;
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError;
import 'package:pub_shelf/browser.dart';
import 'package:pub_shelf/nexus.dart';
import 'package:pub_shelf/shelf.dart';

import 'look.dart';
import 'tinker.dart';
import 'versions.dart';
import 'words.dart';

class Setup extends PairedPage {
  /// `asked` is what the page was opened for, as `kind/name`.
  Setup({
    this.asked,
    this.fetch = fetchText,
    this.openKeys = NexusKey.open,
    this.letIn = const Duration(seconds: 2),
  }) {
    connectWith = Connection.toEach;
  }

  final String? asked;

  /// How Nexus is asked, and where the person's key to it is kept.
  final Fetch fetch;
  final Future<NexusKey> Function() openKeys;

  /// How long between two tries of a page that was paired just now.
  final Duration letIn;

  /// The person's assistant, and the way to look at a candidate.
  late final tinker = HomeTinker(
    () => connection.reach(tinkerApp),
    onEnded: () => unawaited(refresh()),
  );
  late final previewer = Previewer(connection.reach);

  /// The home's services, for a page that knows no other way to them.
  late final backend = LinkBackend((service) => connection.reach(service));

  /// Who lives in the home, and what it runs.
  late final household = Household(backend);

  /// Whether the home's depot answered, if only to refuse. A home that is
  /// being set up may not have one yet.
  bool get hasDepot => switch (_unread) {
    LinkError(fault: FaultCode.unavailable || FaultCode.notServed || null) =>
      false,
    _ => true,
  };

  /// Whether the apps were asked for, whatever came of it.
  bool wasRead = false;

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

  /// Whether the page was paired just now, and a refusal may only mean that the
  /// home has not written it down yet.
  bool lettingIn = false;

  /// Why the apps could not be read, if they could not.
  String? trouble;

  static bool _isApp(String kind) => kind == 'app' || kind.startsWith('app.');

  /// This page decides what runs at home. Where a link could move it, a
  /// person could be led to decide things in a home that is not theirs.
  @override
  bool get movesByLink => false;

  /// The depot is one of the home's services, and a home that is being set up
  /// may not have it yet: where the home itself answers, the page goes on.
  @override
  Future<void> connected() async {
    lettingIn = justPaired;
    await refresh();
    for (var tries = 0; lettingIn && notAnOwner && tries < 5; tries++) {
      await Future<void>.delayed(letIn);
      await refresh();
    }
    if (lettingIn) {
      lettingIn = false;
      notifyListeners();
    }
    if (_unread case final why? when !_answered(why)) {
      await connection.close?.call();
      throw why;
    }
  }

  static bool _answered(Object why) => why is DepotFault || homeAnswered(why);

  /// What kept the apps from being read the last time.
  Object? _unread;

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
      _unread = trouble = null;
    } catch (e) {
      _unread = e;
      notAnOwner = isRefusal(e) && !await _setsUp();
      trouble = inWords(e);
    }
    wasRead = true;
    notifyListeners();
    await shown?.load();
    for (final app in apps) {
      if (app != shown) await app.load();
    }
  }

  /// Whether the home's setup answers this page, which it does for an owner
  /// alone. A home may have no such service: then the depot's word stands.
  Future<bool> _setsUp() async {
    await household.read();
    return household.trouble == null;
  }

  Versions? _known(String kind, String name) =>
      apps.where((a) => a.kind == kind && a.name == name).firstOrNull;

  void show(Versions app) {
    shown = app;
    notifyListeners();
  }
}

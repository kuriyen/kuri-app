// What the front end shows and does, apart from how it is drawn: the screen
// and the harness's hooks both drive this.

import 'package:flutter/foundation.dart';
import 'package:kuri_home/backend.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/format.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/home_who.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError;
import 'package:kuri_shell/kuri_shell.dart' show Dot;

import 'download.dart';

/// A version picked for delivery.
class Pick {
  const Pick(this.kind, this.name, this.version, this.manifest);
  final String kind;
  final String name;
  final String version;
  final Digest manifest;
}

/// The app this page is, as the server that serves it says: the name the
/// depot keeps it under, the channel the server follows, and where the
/// home's setup page is. A change to this page is asked for there, never
/// here: this page is what a change changes.
class ThisApp {
  const ThisApp(this.kind, this.name, this.channel, {this.setup});
  final String kind;
  final String name;
  final String channel;
  final Uri? setup;

  /// Reads the server's `{kind, name, channel, setup?}`, said to the page at
  /// `here`; null if it is not that. A setup page is a page of its own over
  /// https, on another host than this one: on the same, this page could use
  /// the setup page's key, and an owner should not be led there.
  static ThisApp? parse(Object? json, {required Uri here}) => switch (json) {
    {
      'kind': final String kind,
      'name': final String name,
      'channel': final String channel,
    } =>
      ThisApp(kind, name, channel, setup: _page(json['setup'], here)),
    _ => null,
  };

  static Uri? _page(Object? text, Uri here) {
    final page = text is String ? Uri.tryParse(text) : null;
    final apart =
        page != null &&
        page.isScheme('https') &&
        page.host.isNotEmpty &&
        page.host != here.host;
    return apart ? page : null;
  }

  /// The setup page, opened for this app; null where the server names none.
  Uri? get askForAChange =>
      setup?.replace(queryParameters: {'app': '$kind/$name'});
}

class Front extends PairedPage {
  Front({this.letIn = const Duration(seconds: 1)}) {
    connectWith = Connection.toEach;
  }

  /// How long a page paired just now waits before it asks again what the home
  /// refused it.
  final Duration letIn;

  Depot get depot => connection.depot;

  /// This app, when its server says what it is.
  ThisApp? app;

  @override
  Future<void> open(String? ticket, {ThisApp? app}) {
    this.app = app;
    return super.open(ticket);
  }

  /// Starts on `depot` already open, as a test does with a fake one.
  @visibleForTesting
  Future<void> openOn(Depot depot, {ThisApp? app}) {
    this.app = app;
    return enter(
      Connection(
        depot,
        (app) async =>
            throw LinkError(fault: FaultCode.denied, message: 'no $app here'),
      ),
    );
  }

  /// The home's services and who is here, for the apps; null until the home
  /// was asked.
  LinkBackend? backend;
  HomeWho? who;

  /// Why the depot did not say what it has.
  Object? depotTrouble;

  /// The depot is one of the home's services: where it does not answer, the
  /// others may, and the page has those. Only a home of which nothing answers,
  /// not even to say that it has no depot, is not connected.
  @override
  Future<void> connected() async {
    final backend = LinkBackend(connection.reach);
    var (who, _) = await (_whoIsHere(backend), tryDepot()).wait;
    // The home writes down what a new pairing may do only a moment after it
    // is made. Where it let the page into one of the two, once more tells.
    for (
      var tries = 5;
      justPaired && (who.refused || _refused) && tries > 0;
      tries--
    ) {
      if (who.answered || depotTrouble == null) tries = 1;
      say('Paired. The home is about to let this page in…');
      await Future<void>.delayed(letIn);
      final before = who;
      (who, _) = await (
        before.refused ? _whoIsHere(backend) : Future.value(before),
        _refused ? tryDepot() : Future<void>.value(),
      ).wait;
      if (who != before) before.dispose();
    }
    say('Connected');
    if (depotTrouble case final why? when !who.answered && !homeAnswered(why)) {
      await connection.close?.call();
      throw why;
    }
    this.backend = backend;
    this.who = who;
    notifyListeners();
  }

  Future<HomeWho> _whoIsHere(LinkBackend backend) => HomeWho.ask(
    backend,
    paired: Dot(id: connection.home, name: '', standsIn: true),
    gone: 'Someone who left',
  );

  bool get _refused => switch (depotTrouble) {
    LinkError(fault: FaultCode.denied) => true,
    _ => false,
  };

  /// Asks the depot what it has, and notes why if it does not say.
  Future<void> tryDepot() async {
    try {
      await showKinds();
    } catch (e) {
      depotTrouble = e;
      notifyListeners();
    }
  }

  List<KindCount> kinds = const [];
  String? kind;
  List<NameEntry> names = [];
  String? namesNext;
  String? name;
  List<VersionEntry> versions = [];
  String? versionsNext;
  Manifest? detail;

  /// The files of apps downloaded to this device, or on their way.
  final downloads = Downloads();

  /// Picked versions, by manifest digest, in the order picked.
  final Map<Digest, Pick> selected = {};
  Layout layout = Layout.tree;
  bool delivering = false;
  String result = '';
  bool resultIsError = false;

  Future<List<KindCount>> showKinds() async {
    kinds = await depot.kinds();
    depotTrouble = null;
    notifyListeners();
    return kinds;
  }

  /// How full the depot is; null until it says so, and from one that is older
  /// than the question or does not let this page ask it.
  Space? space;

  /// Asks how full it is. Nothing waits for it, and nothing is said where it
  /// does not answer.
  Future<void> showSpace() async {
    try {
      space = await depot.space();
    } catch (_) {
      return; // As last told.
    }
    notifyListeners();
  }

  /// What could not be read when it was last asked for, why, and the way to
  /// ask again; null where all was.
  ({String what, Object why, void Function() again})? unread;
  int _reads = 0;

  /// Reads, and notes for the page if it cannot. Whoever asked hears of it too.
  /// Of two asked for, the later says how it went.
  Future<T> _reading<T>(String what, Future<T> Function() read) async {
    final mine = ++_reads;
    unread = null;
    try {
      return await read();
    } catch (e) {
      if (mine == _reads) {
        unread = (
          what: what,
          why: e,
          again: () => _reading(what, read).ignore(),
        );
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<Page<NameEntry>> showNames(String kind, {bool more = false}) =>
      _reading(kind, () => _showNames(kind, more));

  Future<Page<NameEntry>> _showNames(String kind, bool more) async {
    final page = await depot.list(kind, after: more ? namesNext : null);
    if (!more || this.kind != kind) {
      names = [];
      name = null;
      versions = [];
      versionsNext = null;
      detail = null;
    }
    this.kind = kind;
    names = [...names, ...page.items];
    namesNext = page.next;
    notifyListeners();
    return page;
  }

  Future<Page<VersionEntry>> showVersions(String name, {bool more = false}) =>
      _reading(name, () => _showVersions(name, more));

  Future<Page<VersionEntry>> _showVersions(String name, bool more) async {
    final page = await depot.versions(
      kind!,
      name,
      after: more ? versionsNext : null,
    );
    if (!more || this.name != name) {
      versions = [];
      detail = null;
    }
    this.name = name;
    versions = [...versions, ...page.items];
    versionsNext = page.next;
    notifyListeners();
    return page;
  }

  Future<Manifest> showDetail(String kind, String name, String version) {
    // Not what is in another version, under what is said of this one.
    detail = null;
    return _reading('$name $version', () async {
      final read = await depot.manifest(kind, name, version);
      detail = read;
      notifyListeners();
      return read;
    });
  }

  void select(Pick pick, bool on) {
    if (on) {
      selected[pick.manifest] = pick;
    } else {
      selected.remove(pick.manifest);
    }
    notifyListeners();
  }

  void clearSelected() {
    selected.clear();
    notifyListeners();
  }

  void setLayout(Layout layout) {
    this.layout = layout;
    notifyListeners();
  }

  Future<List<Delivered>> deliver() async {
    delivering = true;
    result = 'Delivering…';
    resultIsError = false;
    notifyListeners();
    try {
      final items = await depot.deliver([...selected.keys], layout);
      result = items
          .map(
            (i) =>
                '${i.kind} ${i.name} ${i.version} in ${i.dir}: '
                '${i.copied} of ${i.files} files written (${size(i.bytes)})',
          )
          .join('\n');
      return items;
    } catch (e) {
      result = '$e';
      resultIsError = true;
      rethrow;
    } finally {
      delivering = false;
      notifyListeners();
    }
  }
}

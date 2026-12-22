// What the front end shows and does, apart from how it is drawn: the screen
// and the harness's hooks both drive this.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:kuri_link/kuri_link.dart'
    show FaultCode, LinkClient, LinkError, PeerAddr, newKey;

import 'depot.dart';
import 'download.dart';
import 'home.dart';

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

  /// Reads the server's `{kind, name, channel, setup?}`; null if it is not
  /// that. A setup page is a page of its own over https.
  static ThisApp? parse(Object? json) => switch (json) {
    {
      'kind': final String kind,
      'name': final String name,
      'channel': final String channel,
    } =>
      ThisApp(kind, name, channel, setup: _page(json['setup'])),
    _ => null,
  };

  static Uri? _page(Object? text) {
    final page = text is String ? Uri.tryParse(text) : null;
    return page != null && page.isScheme('https') && page.host.isNotEmpty
        ? page
        : null;
  }

  /// The setup page, opened for this app; null where the server names none.
  Uri? get askForAChange =>
      setup?.replace(queryParameters: {'app': '$kind/$name'});
}

enum Phase {
  starting,
  unpaired,
  damagedTicket,
  staleTicket,
  pairing,
  connecting,
  ready,
  failed,
}

class Front extends ChangeNotifier {
  Phase phase = Phase.starting;
  String status = 'Starting…';
  bool statusIsError = false;

  /// What the person should know beyond [status], too long for the bar it
  /// sits in: why a link did not pair, and what to do. Shown in the page.
  String? notice;

  Connection? _connection;
  Depot? _depot;
  Depot get depot => _depot!;

  /// How to reach the home's library, once the page is connected; none
  /// where the page has no connection of its own, as in a test.
  Future<LinkClient> Function()? reachLibrary;

  /// This app, when its server says what it is.
  ThisApp? app;

  /// How the page redeems a ticket, and opens the depot once paired:
  /// [pair] and [Connection.open], or a test's stand-ins.
  Future<PeerAddr> Function(Uint8List key, String ticket) pairWith = pair;
  Future<Connection> Function(Uint8List key, PeerAddr home) connectWith =
      Connection.open;

  /// How long pairing waits before it says the ticket may be stale, and
  /// how long at most before it gives up on it. The relay refuses the
  /// temporary key of a ticket that is out of date, and that refusal
  /// reaches the page as no answer at all, so only a deadline tells it
  /// apart from a home that is slow.
  Duration pairingSlow = const Duration(seconds: 15);
  Duration pairingPatience = const Duration(seconds: 45);

  Keep? _keep;

  /// Which ticket is the latest the page tried: a late answer to an
  /// earlier one is not taken.
  int _pairings = 0;

  /// Starts on `depot` already open, as a test does with a fake one.
  @visibleForTesting
  Future<void> openOn(Depot depot, {ThisApp? app}) async {
    _depot = depot;
    this.app = app;
    phase = Phase.ready;
    _say('Connected');
    await showKinds();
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

  void _say(String text, {bool error = false, String? notice}) {
    status = text;
    statusIsError = error;
    this.notice = notice;
    notifyListeners();
  }

  /// Pairs if a ticket came with the page, then connects with what is kept.
  /// `ticket` null means none came; empty means one came damaged.
  Future<void> open(String? ticket, {ThisApp? app}) async {
    this.app = app;
    try {
      final keep = _keep = await Keep.open();
      var key = keep.key;
      var home = keep.home;
      if (ticket != null && ticket.isEmpty) {
        _damaged();
        return;
      }
      if (ticket != null) {
        final attempt = ++_pairings;
        phase = Phase.pairing;
        _say('Pairing through the home\'s relay…');
        final mine = key ?? newKey();
        final ({PeerAddr? home, String? stale, Future<PeerAddr>? late})
        redeemed;
        try {
          redeemed = await _redeem(mine, ticket);
        } on DamagedTicket {
          _damaged();
          return;
        }
        if (redeemed case (home: final PeerAddr paired, stale: _, late: _)) {
          key = mine;
          home = paired;
          await keep.save(mine, paired);
        } else if (key == null || home == null) {
          phase = Phase.staleTicket;
          _say('Not paired', error: true, notice: redeemed.stale);
          if (redeemed.late case final late?) {
            unawaited(_takeLate(attempt, mine, late));
          }
          return;
        }
        // Paired already: the stale ticket changes nothing, and the page
        // goes on with the pairing it keeps.
      }
      if (key == null || home == null) {
        phase = Phase.unpaired;
        _say('Not paired');
        return;
      }
      await _connect(key, home);
    } catch (e) {
      phase = Phase.failed;
      _say('$e', error: true);
      rethrow;
    }
  }

  Future<void> _connect(Uint8List key, PeerAddr home) async {
    phase = Phase.connecting;
    _say('Connecting…');
    _connection = await connectWith(key, home);
    _depot = _connection!.depot;
    reachLibrary = _connection!.library;
    phase = Phase.ready;
    _say('Connected');
    await showKinds();
  }

  /// A pairing the page gave up on that the home answers after all. The
  /// ticket is spent by then, so the page keeps what it paired and goes
  /// on as if it had come in time, unless it has moved on since: another
  /// ticket tried here, or a pairing kept since by this tab or another
  /// (opening a new link in a new tab is the usual next step), stands.
  Future<void> _takeLate(
    int attempt,
    Uint8List key,
    Future<PeerAddr> late,
  ) async {
    final PeerAddr home;
    try {
      home = await late;
    } catch (_) {
      return;
    }
    bool current() => attempt == _pairings && phase == Phase.staleTicket;
    if (!current()) return;
    final keep = _keep!;
    try {
      await keep.reload();
      if (!current() || keep.home != null) return;
      await keep.save(key, home);
      await _connect(key, home);
    } catch (e) {
      phase = Phase.failed;
      _say('$e', error: true);
    }
  }

  void _damaged() {
    phase = Phase.damagedTicket;
    _say(
      'The ticket after the # is damaged: copy it again, whole',
      error: true,
    );
  }

  static const _once = 'A link pairs once, within 10 minutes of being made';

  static const _waiting =
      'No answer from the home through its relay yet. $_once…';

  static const _staleOrOff =
      'No answer from the home through its relay. $_once: if this one is '
      'older, or was used already, ask for a new one. If it is new, the '
      'home may be off.';

  /// Redeems `ticket` for `key`: the home's address, or, for a ticket
  /// the home refused or never answered, why it is no good, to show, and
  /// the pairing still under way if it was only given up on. Other errors
  /// go up as they are.
  Future<({PeerAddr? home, String? stale, Future<PeerAddr>? late})> _redeem(
    Uint8List key,
    String ticket,
  ) async {
    final slow = Timer(pairingSlow, () {
      if (phase == Phase.pairing) _say(status, notice: _waiting);
    });
    // Future.sync: a pairing that throws at once is caught below as well.
    final attempt = Future.sync(() => pairWith(key, ticket));
    try {
      return (
        home: await attempt.timeout(pairingPatience),
        stale: null,
        late: null,
      );
    } on TimeoutException {
      return (home: null, stale: _staleOrOff, late: attempt);
    } on LinkError catch (e) {
      if (e.fault == FaultCode.denied) {
        return (
          home: null,
          stale:
              'The home refused this link: it was used already, is more '
              'than 10 minutes old, or was withdrawn. Ask for a new one.',
          late: null,
        );
      }
      // Never answered (no way through, or a stream that broke): the same,
      // to the person, as running out of patience. The text was read as a
      // ticket before, so it is not a damaged one.
      if (e.fault == null) {
        return (home: null, stale: _staleOrOff, late: null);
      }
      rethrow;
    } finally {
      slow.cancel();
    }
  }

  Future<List<KindCount>> showKinds() async {
    kinds = await depot.kinds();
    notifyListeners();
    return kinds;
  }

  Future<Page<NameEntry>> showNames(String kind, {bool more = false}) async {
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

  Future<Page<VersionEntry>> showVersions(
    String name, {
    bool more = false,
  }) async {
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

  Future<Manifest> showDetail(String kind, String name, String version) async {
    detail = await depot.manifest(kind, name, version);
    notifyListeners();
    return detail!;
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

String size(int n) => n < 1024
    ? '$n B'
    : n < 1 << 20
    ? '${(n / 1024).toStringAsFixed(1)} KiB'
    : n < 1 << 30
    ? '${(n / (1 << 20)).toStringAsFixed(1)} MiB'
    : '${(n / (1 << 30)).toStringAsFixed(1)} GiB';

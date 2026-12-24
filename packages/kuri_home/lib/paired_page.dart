// A page of the home's, as far as they are all the same: it pairs by the
// ticket in the link it was opened with, keeps that pairing, and connects.
// What it shows then is its own.

import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:kuri_link/kuri_link.dart'
    show FaultCode, LinkError, PeerAddr, newKey;

import 'home.dart';

enum Phase {
  starting,
  unpaired,
  damagedTicket,
  staleTicket,

  /// The link is for another home than the page's: see [PairedPage.other].
  otherHome,
  pairing,
  connecting,
  ready,
  failed,
}

/// What a page that is paired was opened with: a link for another home. Its
/// ticket is not redeemed, so the other home has heard nothing.
class OtherHome {
  const OtherHome(this.mine, this.theirs, this._ticket);

  /// The home the page is paired with, and the link's, as [toldApart] shows
  /// them.
  final String mine, theirs;

  final String _ticket;
}

/// The first digits of a home's id, for a person to know it by.
String shortId(String id) => _first(id, _digits);

const _digits = 10;

String _first(String id, int n) => id.length > n ? id.substring(0, n) : id;

/// The [shortId]s of two homes, longer where they begin alike, so that a
/// person sees they are not the same: whoever makes a link may look for a key
/// whose id begins as another's.
(String, String) toldApart(String a, String b) {
  var same = 0;
  while (same < a.length && same < b.length && a[same] == b[same]) {
    same++;
  }
  final shown = max(_digits, same + 4);
  return (_first(a, shown), _first(b, shown));
}

abstract class PairedPage extends ChangeNotifier {
  Phase phase = Phase.starting;
  String status = 'Starting…';
  bool statusIsError = false;

  /// What the person should know beyond [status], too long for the bar it
  /// sits in: why a link did not pair, and what to do. Shown in the page.
  String? notice;

  Connection? _connection;

  /// The way into the home, once [phase] is [Phase.ready].
  Connection get connection => _connection!;

  /// How the page redeems a ticket, and connects once paired: [pair] and
  /// [Connection.open], or a test's stand-ins.
  Future<PeerAddr> Function(Uint8List key, String ticket) pairWith = pair;
  PeerAddr Function(String ticket) readTicket = ticketHome;
  Uint8List Function() freshKey = newKey;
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

  /// Whether it was paired now, and not when it was opened before. The home may
  /// let it in only a moment after that, once it has written it down.
  bool get justPaired => _justPaired;
  bool _justPaired = false;

  /// The other home, while [phase] is [Phase.otherHome].
  OtherHome? other;

  /// The home this page is paired with, as a [shortId], or, while the person
  /// is asked about another, as it is shown beside that; null while it is
  /// paired with none.
  String? get pairedWith => switch (_keep?.home) {
    final home? => phase == Phase.otherHome ? other!.mine : shortId(home.id),
    null => null,
  };

  /// Whether the person can move the page to another home by a link. Where
  /// they cannot, they [unpair] it first and open the link again.
  bool get movesByLink => true;

  /// Which ticket is the latest the page tried: a late answer to an
  /// earlier one is not taken.
  int _pairings = 0;

  /// Loads what the page shows first, once it is connected.
  @protected
  Future<void> connected();

  /// Goes on with `connection`, already open: the one just made, or one a
  /// test made up.
  Future<void> enter(Connection connection) async {
    _connection = connection;
    phase = Phase.ready;
    say('Connected');
    await connected();
  }

  /// Why the page cannot go on, once [phase] is [Phase.failed].
  Object? failure;

  /// The page cannot go on.
  void failed(Object why) {
    failure = why;
    phase = Phase.failed;
    say('$why', error: true);
  }

  /// Says how the page is doing.
  @protected
  void say(String text, {bool error = false, String? notice}) {
    status = text;
    statusIsError = error;
    this.notice = notice;
    notifyListeners();
  }

  /// Pairs if a ticket came with the page, then connects with what is kept.
  /// `ticket` null means none came; empty means one came damaged.
  ///
  /// Anyone can make a link, and the address of this page says nothing of
  /// the home behind it. So a page that is paired does not redeem a ticket
  /// for another home: it asks, in [Phase.otherHome].
  Future<void> open(String? ticket) => _open(ticket, moving: false);

  /// Goes on with the page's own home, and leaves the link alone.
  Future<void> stay() => _open(null, moving: false);

  /// Moves the page to the [other] home, as the person said.
  Future<void> move() {
    if (!movesByLink) throw StateError('unpaired first, then paired again');
    return _open(other!._ticket, moving: true);
  }

  /// Forgets the page's home. The home goes on listing this browser until
  /// someone there removes it.
  Future<void> unpair() async {
    await (_keep ??= await Keep.open()).clear();
    other = null;
    phase = Phase.unpaired;
    say('Not paired');
  }

  Future<void> _open(String? ticket, {required bool moving}) async {
    try {
      final keep = _keep = await Keep.open();
      // Another tab may have paired since this one read it.
      await keep.reload();
      other = null;
      var key = keep.key;
      var home = keep.home;
      if (ticket != null && ticket.isEmpty) {
        _damaged();
        return;
      }
      if (ticket != null && !moving && key != null && home != null) {
        final String theirs;
        try {
          theirs = readTicket(ticket).id;
        } on DamagedTicket {
          _damaged();
          return;
        }
        if (theirs != home.id) {
          final (ours, its) = toldApart(home.id, theirs);
          other = OtherHome(ours, its, ticket);
          phase = Phase.otherHome;
          say('This link is for another home');
          return;
        }
      }
      if (ticket != null) {
        final attempt = ++_pairings;
        phase = Phase.pairing;
        say('Pairing through the home\'s relay…');
        // Another home gets a key of its own, so that no two homes know this
        // browser by the same one.
        final mine = moving ? freshKey() : key ?? freshKey();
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
          _justPaired = true;
          await keep.save(mine, paired);
        } else if (moving && home != null) {
          phase = Phase.staleTicket;
          say('Not moved', error: true, notice: '${redeemed.stale} $_stays');
          return;
        } else if (key == null || home == null) {
          phase = Phase.staleTicket;
          say('Not paired', error: true, notice: redeemed.stale);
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
        say('Not paired');
        return;
      }
      await _connect(key, home);
    } catch (e) {
      failed(e);
      rethrow;
    }
  }

  Future<void> _connect(Uint8List key, PeerAddr home) async {
    phase = Phase.connecting;
    say('Connecting…');
    await enter(await connectWith(key, home));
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
      _justPaired = true;
      await _connect(key, home);
    } catch (e) {
      failed(e);
    }
  }

  void _damaged() {
    phase = Phase.damagedTicket;
    say('The ticket after the # is damaged: copy it again, whole', error: true);
  }

  static const _once = 'A link pairs once, within 10 minutes of being made';

  static const _stays =
      'This page still has the home it had: open it without the link to go '
      'on there.';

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
      if (phase == Phase.pairing) say(status, notice: _waiting);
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
      // ticket before, so it is not a damaged one. So is a device that answers
      // and pairs nobody.
      if (e.fault == null || e.fault == FaultCode.notServed) {
        return (home: null, stale: _staleOrOff, late: null);
      }
      rethrow;
    } finally {
      slow.cancel();
    }
  }
}

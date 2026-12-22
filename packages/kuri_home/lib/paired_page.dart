// A page of the home's, as far as they are all the same: it pairs by the
// ticket in the link it was opened with, keeps that pairing, and connects.
// What it shows then is its own.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_link/kuri_link.dart'
    show FaultCode, LinkError, PeerAddr, newKey;

import 'home.dart';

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
  Future<void> open(String? ticket) async {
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
        say('Pairing through the home\'s relay…');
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
      // ticket before, so it is not a damaged one.
      if (e.fault == null) {
        return (home: null, stale: _staleOrOff, late: null);
      }
      rethrow;
    } finally {
      slow.cancel();
    }
  }
}

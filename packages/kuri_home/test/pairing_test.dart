// Opening the page with a ticket: one that is spent, out of date or never
// answered ends in words the person can act on, not in a wait without end.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError, PeerAddr;
import 'package:shared_preferences/shared_preferences.dart';

final _key = Uint8List.fromList(List.filled(32, 7));
const _kept = PeerAddr(id: 'kept', addrs: [], relays: ['https://relay.test']);
const _new = PeerAddr(id: 'new', addrs: [], relays: ['https://relay.test']);
final _another = Uint8List.fromList(List.filled(32, 9));

/// A key kept from before, and a home too if `paired`.
void keep({bool paired = false}) => SharedPreferences.setMockInitialValues({
  'kuri-pub.key': base64.encode(_key),
  if (paired)
    'kuri-pub.home': jsonEncode({
      'id': _kept.id,
      'addrs': _kept.addrs,
      'relays': _kept.relays,
    }),
});

/// What `connectWith` throws, so a test sees the page went on to connect.
class Connected implements Exception {
  Connected(this.key, this.home);
  final Uint8List key;
  final PeerAddr home;
}

/// A page that shows nothing of its own.
class Bare extends PairedPage {
  @override
  Future<void> connected() async {}
}

/// The page still has, or now has, `home`, which knows it by `key`.
Future<void> keeps(PeerAddr home, Uint8List key) async {
  final kept = await Keep.open();
  expect(kept.home?.id, home.id);
  expect(kept.key, key);
}

/// A page opened with a ticket for `ticket`, whose pairing goes as `pairs`.
Bare page(Future<PeerAddr> Function() pairs, {PeerAddr ticket = _kept}) =>
    _set(Bare(), pairs, ticket);

T _set<T extends PairedPage>(
  T page,
  Future<PeerAddr> Function() pairs,
  PeerAddr ticket,
) => page
  ..pairingSlow = const Duration(milliseconds: 20)
  ..pairingPatience = const Duration(milliseconds: 80)
  ..pairWith = ((key, ticket) => pairs())
  ..readTicket = ((_) => ticket)
  ..freshKey = (() => _another)
  ..connectWith = ((key, home) => throw Connected(key, home));

/// A page that a link does not move.
class _Fixed extends Bare {
  @override
  bool get movesByLink => false;
}

Matcher connectsTo(PeerAddr home, Uint8List key) => throwsA(
  isA<Connected>()
      .having((c) => c.home.id, 'home', home.id)
      .having((c) => c.key, 'key', key),
);

/// A page that notes how it stood when it was told to load.
class _Loading extends PairedPage {
  (Phase, String, Depot)? loaded;

  @override
  Future<void> connected() async {
    loaded = (phase, status, connection.depot);
  }
}

void main() {
  test('a ticket never answered says so, then gives up on it', () async {
    keep();
    final f = page(() => Completer<PeerAddr>().future);
    final said = <(Phase, String?)>[];
    f.addListener(() => said.add((f.phase, f.notice)));
    await f.open('KURI-LINK:ANY');
    // While it still waits: the note, before giving up.
    expect([
      for (final (phase, notice) in said)
        if (phase == Phase.pairing) notice,
    ], contains(allOf(startsWith('No answer'), endsWith('…'))));
    expect(f.phase, Phase.staleTicket);
    expect(f.statusIsError, isTrue);
    expect(f.notice, contains('10 minutes'));
    expect(f.notice, contains('may be off'));
    expect(f.notice, isNot(contains('yet')), reason: 'it gave up');
  });

  test('a ticket the home refused is named as spent or out of date', () async {
    keep();
    final f = page(
      () => throw const LinkError(fault: FaultCode.denied, message: 'no'),
    );
    await f.open('KURI-LINK:ANY');
    expect(f.phase, Phase.staleTicket);
    expect(f.notice, startsWith('The home refused this link'));
  });

  test('no way through to the home is the same as no answer', () async {
    for (final none in const [
      LinkError(message: 'timed out'),
      LinkError(fault: FaultCode.notServed, message: 'x'),
    ]) {
      keep();
      final f = page(() => throw none);
      await f.open('KURI-LINK:ANY');
      expect(f.phase, Phase.staleTicket);
      expect(f.notice, contains('may be off'));
    }
  });

  test('text that is not a ticket is a damaged ticket', () async {
    keep();
    final f = page(() => throw const DamagedTicket('not a pairing ticket'));
    await f.open('KURI-LINK:ANY');
    expect(f.phase, Phase.damagedTicket);
  });

  test('a page paired already goes on with its pairing', () async {
    keep(paired: true);
    final f = page(
      () => throw const LinkError(fault: FaultCode.denied, message: 'no'),
    );
    final opening = f.open('KURI-LINK:ANY');
    await expectLater(
      opening,
      throwsA(
        isA<Connected>()
            .having((c) => c.home.id, 'home', _kept.id)
            .having((c) => c.key, 'key', _key),
      ),
    );
  });

  test('a ticket redeemed is kept, and the page connects with it', () async {
    keep();
    final f = page(() async => _new);
    await expectLater(f.open('KURI-LINK:ANY'), connectsTo(_new, _key));
    final kept = await Keep.open();
    expect(kept.home?.id, _new.id);
    expect(kept.key, _key);
  });

  test('a link for the home the page has pairs again, unasked', () async {
    keep(paired: true);
    const moved = PeerAddr(id: 'kept', addrs: [], relays: ['https://two.test']);
    final f = page(() async => moved);
    await expectLater(f.open('KURI-LINK:ANY'), connectsTo(_kept, _key));
    expect((await Keep.open()).home?.relays, moved.relays);
  });

  group('a link for another home', () {
    var redeemed = 0;
    Future<PeerAddr> pairs() async {
      redeemed++;
      return _new;
    }

    setUp(() {
      redeemed = 0;
      keep(paired: true);
    });

    test('is not redeemed before the person has said so', () async {
      final f = page(pairs, ticket: _new);
      await f.open('KURI-LINK:ANY');
      expect(f.phase, Phase.otherHome);
      expect((f.other!.mine, f.other!.theirs), (_kept.id, _new.id));
      expect(redeemed, 0);
      await keeps(_kept, _key);
    });

    test('is left alone by a person who stays', () async {
      final f = page(pairs, ticket: _new);
      await f.open('KURI-LINK:ANY');
      await expectLater(f.stay(), connectsTo(_kept, _key));
      expect(redeemed, 0);
      expect(f.other, isNull);
      expect((await Keep.open()).home?.id, _kept.id);
    });

    test('moves the page of a person who says so, with a new key', () async {
      final f = page(pairs, ticket: _new);
      await f.open('KURI-LINK:ANY');
      await expectLater(f.move(), connectsTo(_new, _another));
      expect(redeemed, 1);
      await keeps(_new, _another);
    });

    test('that is spent leaves the page its home', () async {
      final f = page(
        () => throw const LinkError(fault: FaultCode.denied, message: 'no'),
        ticket: _new,
      );
      await f.open('KURI-LINK:ANY');
      await f.move();
      expect(f.phase, Phase.staleTicket);
      expect(f.notice, startsWith('The home refused this link'));
      expect(f.notice, contains('still has the home it had'));
      await keeps(_kept, _key);
    });

    test('never moves a page that is not to be moved', () async {
      final f = _set(_Fixed(), pairs, _new);
      await f.open('KURI-LINK:ANY');
      expect(f.phase, Phase.otherHome);
      expect(f.move, throwsStateError);
      expect(redeemed, 0);
      // Unpaired first, the same link pairs it.
      await f.unpair();
      expect(f.phase, Phase.unpaired);
      final kept = await Keep.open();
      expect((kept.home, kept.key), (null, null));
      await expectLater(f.open('KURI-LINK:ANY'), connectsTo(_new, _another));
    });

    test('that begins as the page\'s home does is shown beside it as far as '
        'they differ, wherever the page names its home', () async {
      SharedPreferences.setMockInitialValues({
        'kuri-pub.key': base64.encode(_key),
        'kuri-pub.home': jsonEncode({
          'id': 'd4e4de9b49a7c0ffee',
          'addrs': <String>[],
          'relays': <String>[],
        }),
      });
      final f = page(
        pairs,
        ticket: const PeerAddr(id: 'd4e4de9b49a7c1ffee', addrs: [], relays: []),
      );
      await f.open('KURI-LINK:ANY');
      expect(f.phase, Phase.otherHome);
      expect(f.other!.theirs, 'd4e4de9b49a7c1ffe');
      expect(f.other!.mine, 'd4e4de9b49a7c0ffe');
      expect(f.pairedWith, f.other!.mine);
      // Asked about no other, it is short again.
      await f.open(null).catchError((_) {});
      expect(f.pairedWith, 'd4e4de9b49');
    });

    test('is known by what another tab paired since', () async {
      final f = page(pairs, ticket: _new);
      await f.open(null).catchError((_) {});
      SharedPreferences.setMockInitialValues({
        'kuri-pub.key': base64.encode(_key),
        'kuri-pub.home': jsonEncode({'id': 'new', 'addrs': [], 'relays': []}),
      });
      await expectLater(f.open('KURI-LINK:ANY'), connectsTo(_new, _key));
    });
  });

  test('a damaged ticket is told on a page that is paired', () async {
    keep(paired: true);
    final f = page(() async => _new)
      ..readTicket = (_) => throw const DamagedTicket('not a pairing ticket');
    await f.open('KURI-LINK:ANY');
    expect(f.phase, Phase.damagedTicket);
    expect((await Keep.open()).home?.id, _kept.id);
  });

  test('two homes are told apart by the first digits of their ids', () {
    expect(toldApart('d4e4de9b49a7c0ffee', '07aa31c2f0d9b1e2'), (
      'd4e4de9b49',
      '07aa31c2f0',
    ));
    expect(toldApart('short', 'other'), ('short', 'other'));
    // By more of them, where whoever made the link sought a key alike.
    expect(toldApart('d4e4de9b49a7c0ffee', 'd4e4de9b49a7c1ffee'), (
      'd4e4de9b49a7c0ffe',
      'd4e4de9b49a7c1ffe',
    ));
    expect(toldApart('d4e4de9b49a7', 'd4e4de9b49b7'), (
      'd4e4de9b49a7',
      'd4e4de9b49b7',
    ));
  });

  test('a pairing given up on that comes in late is kept', () async {
    keep();
    final answer = Completer<PeerAddr>();
    final f = page(() => answer.future);
    await f.open('KURI-LINK:ANY');
    expect(f.phase, Phase.staleTicket);
    // The home pairs the key after the page stopped waiting: the ticket is
    // spent, so a page that dropped this would be paired nowhere.
    answer.complete(_new);
    await pumpEventQueue();
    final kept = await Keep.open();
    expect(kept.home?.id, _new.id);
    expect(kept.key, _key);
    expect(f.phase, Phase.failed, reason: 'it went on to connect');
    expect(f.status, contains('Connected'));
  });

  test('a late pairing does not undo a pairing made since', () async {
    keep();
    final first = Completer<PeerAddr>();
    var asked = 0;
    final f = page(() => asked++ == 0 ? first.future : Future.value(_kept));
    await f.open('KURI-LINK:FIRST');
    expect(f.phase, Phase.staleTicket);
    // A new link, which pairs at once; then the first answers after all.
    await expectLater(f.open('KURI-LINK:SECOND'), throwsA(isA<Connected>()));
    first.complete(_new);
    await pumpEventQueue();
    expect((await Keep.open()).home?.id, _kept.id);
  });

  test('a late pairing does not undo one another tab kept since', () async {
    keep();
    final answer = Completer<PeerAddr>();
    final f = page(() => answer.future);
    await f.open('KURI-LINK:ANY');
    expect(f.phase, Phase.staleTicket);
    // Another tab opens a new link and pairs: the store changes under this
    // tab's copy of it.
    keep(paired: true);
    answer.complete(_new);
    await pumpEventQueue();
    expect(f.phase, Phase.staleTicket);
    expect((await Keep.open()).home?.id, _kept.id);
  });

  test('only the latest ticket tried is taken when it comes late', () async {
    keep();
    final first = Completer<PeerAddr>(), second = Completer<PeerAddr>();
    var asked = 0;
    final f = page(() => asked++ == 0 ? first.future : second.future);
    await f.open('KURI-LINK:FIRST');
    await f.open('KURI-LINK:SECOND');
    first.complete(_new);
    await pumpEventQueue();
    expect((await Keep.open()).home, isNull);
    second.complete(_kept);
    await pumpEventQueue();
    expect((await Keep.open()).home?.id, _kept.id);
  });

  test('a late pairing does not take over a page opened again', () async {
    keep();
    final answer = Completer<PeerAddr>();
    final f = page(() => answer.future);
    await f.open('KURI-LINK:ANY');
    expect(f.phase, Phase.staleTicket);
    // Told the link is stale, the person opens the page again, with a link
    // that came damaged: they have moved on from the stale one.
    await f.open('');
    expect(f.phase, Phase.damagedTicket);
    answer.complete(_new);
    await pumpEventQueue();
    expect(f.phase, Phase.damagedTicket);
    expect((await Keep.open()).home, isNull);
  });

  test('a late pairing that fails changes nothing', () async {
    keep();
    final answer = Completer<PeerAddr>();
    final f = page(() => answer.future);
    await f.open('KURI-LINK:ANY');
    answer.completeError(const LinkError(message: 'gone'));
    await pumpEventQueue();
    expect(f.phase, Phase.staleTicket);
    expect((await Keep.open()).home, isNull);
  });

  test('once connected, the page is ready before it loads anything', () async {
    keep();
    final depot = Depot(MemoryDepot());
    final p = _Loading()
      ..pairWith = ((key, ticket) async => _new)
      ..connectWith = (key, home) async {
        expect(key, _key);
        expect(home, same(_new));
        return Connection(depot, (app) => throw 'not asked');
      };
    await p.open('KURI-LINK:ANY');
    expect(p.loaded, (Phase.ready, 'Connected', depot));
  });

  test('another failure is shown as it is', () async {
    keep();
    final f = page(
      () => throw const LinkError(fault: FaultCode.app, message: 'broke'),
    );
    await expectLater(f.open('KURI-LINK:ANY'), throwsA(isA<LinkError>()));
    expect(f.phase, Phase.failed);
    expect(f.status, contains('broke'));
  });
}

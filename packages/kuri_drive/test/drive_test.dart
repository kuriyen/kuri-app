// The folders as they are kept, and what is changed in them.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/src/api.dart';
import 'package:kuri_drive/src/drive.dart';
import 'package:kuri_drive/src/order.dart';
import 'package:kuri_shell/kuri_shell.dart' hide Entry;
import 'package:kuri_shell/testing.dart';

import 'fake_drive.dart';

Matcher refused(String code) =>
    throwsA(isA<BackendError>().having((e) => e.code, 'code', code));

void main() {
  late FakeDrive home;
  late FakeHost host;
  late Drive drive;

  setUp(() {
    home = FakeDrive();
    host = FakeHost();
    drive = Drive(Shell(who: FakeWho(), backend: home, host: host));
    addTearDown(drive.stop);
  });

  Future<Listing> read(String path) async {
    final l = drive.folder('Family', path);
    await drive.read(l);
    return l;
  }

  List<String> names(Listing l) => [for (final e in drive.inOrder(l)) e.name];

  test('a folder is read a page at a time, and shown from the first', () async {
    for (var i = 0; i < 5; i++) {
      home.put('f$i', bytes: [i]);
    }
    home.page = 2;
    final l = drive.folder('Family', '');
    final shown = <int>[];
    drive.addListener(() => shown.add(l.entries.length));
    await drive.read(l);
    expect(names(l), ['f0', 'f1', 'f2', 'f3', 'f4']);
    expect(shown, [0, 2, 4, 5, 5]);
    expect(home.args.map((a) => a['after']), [null, 'f1', 'f3']);
    expect((l.loaded, l.loading, l.cut), (true, false, false));

    // The next time the old stays until the new is whole.
    home.put('f5', bytes: [5]);
    shown.clear();
    await drive.read(l);
    expect(shown.toSet(), {5, 6});
  });

  test('a folder without end is cut, and says so', () async {
    var n = 0;
    final endless = FakeBackend()
      ..on(driveContract, 'list', (_) {
        final names = [for (var i = 0; i < 1000; i++) '${n++}'];
        return {
          'items': [for (final name in names) Node.file(const []).as(name)],
          'next': names.last,
        };
      });
    final drive = Drive(Shell(who: FakeWho(), backend: endless, host: host));
    final l = drive.folder('Family', '');
    await drive.read(l);
    expect((l.entries.length, l.cut), (Drive.most, true));
    expect(endless.calls, hasLength(20));
  });

  test('what was just read is not asked for again', () async {
    final l = await read('');
    drive.come(l);
    expect(home.asked, ['list']);
  });

  test('of two readings only the last is heard', () async {
    home.put('old', bytes: []);
    final slow = Completer<void>();
    home.gate = slow.future;
    final l = drive.folder('Family', '');
    final first = drive.read(l);
    home.gate = null;
    home.put('new', bytes: []);
    final second = drive.read(l);
    await second;
    expect(names(l), ['new', 'old']);
    home.at('')!.inside!.clear();
    slow.complete();
    await first;
    expect(names(l), ['new', 'old']);
  });

  test(
    'a folder that is gone is empty, and the places are asked for',
    () async {
      home.put('trip/a', bytes: []);
      final l = await read('trip');
      home.at('')!.inside!.clear();
      await drive.read(l);
      await pumpEventQueue();
      expect((l.loaded, l.trouble?.code), (false, 'not_found'));
      expect(home.asked.last, 'places');
    },
  );

  test('a folder that cannot be read for now stays as it was', () async {
    home.put('a', bytes: []);
    final l = await read('');
    home.trouble = const BackendError('unreachable', offline: true);
    await drive.read(l);
    expect(names(l), ['a']);
    expect((l.trouble?.offline, l.loading), (true, false));
  });

  test('a new folder is there at once', () async {
    final l = await read('');
    await drive.makeFolder('Family', '', ' trip ');
    expect(names(l), ['trip']);
    expect(home.asked, ['list', 'mkdir trip'], reason: 'no second reading');
    await expectLater(drive.makeFolder('Family', '', 'Trip'), refused('taken'));
    for (final bad in ['', '  ', 'a/b', 'a:']) {
      await expectLater(
        drive.makeFolder('Family', '', bad),
        refused('bad_name'),
      );
    }
  });

  test('a new name takes the old one\'s place', () async {
    home
      ..put('a.txt', bytes: [1])
      ..put('b.txt', bytes: [2]);
    final l = await read('');
    final a = l.entries.first;
    await expectLater(
      drive.rename('Family', 'a.txt', a, 'b.txt'),
      refused('taken'),
    );
    await expectLater(
      drive.rename('Family', 'a.txt', a, 'B.TXT'),
      refused('taken'),
      reason: 'though nothing is called just that',
    );
    await drive.rename('Family', 'a.txt', a, 'c.txt');
    expect(names(l), ['b.txt', 'c.txt']);
  });

  test(
    'what was changed elsewhere is not moved, removed or tried again',
    () async {
      home.put('a.txt', bytes: [1]);
      final l = await read('');
      final seen = l.entries.single;
      home.put('a.txt', bytes: [1, 2]);
      await expectLater(
        drive.rename('Family', 'a.txt', seen, 'c.txt'),
        refused('conflict'),
      );
      await expectLater(
        drive.remove('Family', 'a.txt', seen),
        refused('conflict'),
      );
      expect(home.asked.where((a) => a.startsWith('move')), hasLength(1));
      expect(home.at('a.txt')!.bytes, [1, 2]);
    },
  );

  test('a folder that moves takes along what was known in it', () async {
    home
      ..put('trip/day/a', bytes: [])
      ..put('old/x', bytes: []);
    final top = await read('');
    final day = await read('trip/day');
    final old = await read('old');
    await drive.move('Family', 'trip', top.entries.last, 'old/trip');
    expect(names(top), ['old']);
    expect(names(old), ['trip', 'x']);
    expect(drive.folder('Family', 'trip/day'), isNot(same(day)));
    expect(names(await read('old/trip/day')), ['a']);
  });

  test('what is removed can be put back, where that is still free', () async {
    home.put('trip/a.txt', bytes: [1]);
    final l = await read('trip');
    final putBack = await drive.remove(
      'Family',
      'trip/a.txt',
      l.entries.single,
    );
    expect(names(l), isEmpty);
    await putBack();
    expect(names(l), ['a.txt']);
    await expectLater(putBack(), refused('no_way_back'));

    final again = await drive.remove('Family', 'trip/a.txt', l.entries.single);
    home.put('trip/a.txt', bytes: [9]);
    await expectLater(again(), refused('taken'));
  });

  test('a change made while a folder is read is not lost by it', () async {
    final l = await read('');
    final slow = Completer<void>();
    home.gate = slow.future;
    final reading = drive.read(l);
    await pumpEventQueue();
    drive.has(
      'Family',
      '',
      Item(
        name: 'new',
        dir: false,
        size: 0,
        modified: DateTime(2026),
        tag: 't',
      ),
    );
    expect(names(l), ['new']);
    home.put('new', bytes: []);
    slow.complete();
    await reading;
    await pumpEventQueue();
    expect(names(l), ['new']);
    expect(home.asked.where((a) => a == 'list'), hasLength(3));
  });

  test('how it is sorted is kept', () async {
    home
      ..put('a', bytes: [1])
      ..put('b', bytes: [1, 2]);
    final l = await read('');
    expect(names(l), ['a', 'b']);
    drive.sort(SortBy.size, down: true);
    expect(names(l), ['b', 'a']);
    final later = Drive(Shell(who: FakeWho(), backend: home, host: host));
    await later.start();
    expect((later.by, later.down), (SortBy.size, true));
    host.store['order'] = 'colour';
    final odd = Drive(Shell(who: FakeWho(), backend: home, host: host));
    await odd.start();
    expect((odd.by, odd.down), (SortBy.name, false));
  });

  test('an answer that is none of the contract\'s is said to be one', () async {
    final odd = FakeBackend()
      ..on(
        driveContract,
        'places',
        (_) => [
          {'place': 1},
        ],
      )
      ..on(driveContract, 'stat', (_) => null);
    final client = DriveClient(odd);
    await expectLater(client.places(), refused('bad_answer'));
    await expectLater(client.stat('F', 'a'), refused('bad_answer'));
    expect(() => DriveClient.kept({'stored': true}), refused('bad_answer'));
  });
}

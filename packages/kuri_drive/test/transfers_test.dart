// Files on their way: how many at once, a name that is taken, and what is cut
// off or changed on the way.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/src/api.dart';
import 'package:kuri_drive/src/drive.dart';
import 'package:kuri_drive/src/transfers.dart';
import 'package:kuri_shell/kuri_shell.dart' hide Entry;
import 'package:kuri_shell/testing.dart';

import 'fake_drive.dart';

void main() {
  late FakeDrive home;
  late FakeHost host;
  late Drive drive;
  late Place family;
  late List<Duration> waits;
  Transfers transfers() => drive.transfers;

  setUp(() async {
    home = FakeDrive();
    host = FakeHost();
    waits = [];
    drive = Drive(
      Shell(who: FakeWho(), backend: home, host: host),
      pause: (d) async => waits.add(d),
    );
    addTearDown(drive.stop);
    await drive.readPlaces();
    family = drive.places!.first;
  });

  List<Stage> stages() => [for (final j in transfers().jobs) j.stage];
  Sending sending(int i) => transfers().jobs[i] as Sending;

  Future<Item> seen(String path) => drive.client.stat('Family', path);

  group('sent', () {
    test('three go at once, and the rest as there is room', () async {
      home.holds = true;
      transfers().send(family, '', [for (var i = 0; i < 5; i++) file('f$i')]);
      await pumpEventQueue();
      expect(home.sending, hasLength(3));
      expect(transfers().busy, isTrue);
      await home.sending[1].release();
      await pumpEventQueue();
      expect(home.sending, hasLength(4));
      expect(stages(), [
        Stage.going,
        Stage.done,
        Stage.going,
        Stage.going,
        Stage.waiting,
      ]);
      home.holds = false;
      for (final s in [...home.sending]) {
        await s.release();
      }
      await pumpEventQueue();
      expect(stages().toSet(), {Stage.done});
      expect(home.at('')!.inside!.keys, hasLength(5));
    });

    test('one that arrived is in its folder at once', () async {
      home.put('trip');
      final l = drive.folder('Family', 'trip');
      await drive.read(l);
      transfers().send(family, 'trip', [file('a.txt')]);
      await pumpEventQueue();
      expect(l.entries.single.name, 'a.txt');
      expect(home.asked.last, 'put trip/a.txt');
      expect(home.args.last['replace'], isNull);
    });

    test('a name that is taken is asked about, with what has it', () async {
      home.put('a.txt', bytes: [9, 9]);
      transfers().send(family, '', [file('a.txt')]);
      await pumpEventQueue();
      expect(stages(), [Stage.asking]);
      expect(sending(0).there!.size, 2);
      expect((transfers().busy, transfers().loses), (false, true));

      transfers().answer(sending(0), Answer.replace);
      await pumpEventQueue();
      expect(stages(), [Stage.done]);
      expect(home.at('a.txt')!.bytes, [1, 2, 3]);
      expect(home.places.first.trash, hasLength(1), reason: 'the old one');
    });

    test('what is replaced is what was shown, or it is asked again', () async {
      home.put('a.txt', bytes: [9]);
      transfers().send(family, '', [file('a.txt')]);
      await pumpEventQueue();
      home.put('a.txt', bytes: [8, 8, 8, 8]);
      transfers().answer(sending(0), Answer.replace);
      await pumpEventQueue();
      expect(stages(), [Stage.asking]);
      expect(sending(0).there!.size, 4);
      expect(home.at('a.txt')!.bytes, [8, 8, 8, 8]);
    });

    test('to keep both takes the next name that is free', () async {
      home
        ..put('a.txt', bytes: [9])
        ..put('A (2).txt', bytes: [9]);
      transfers().send(family, '', [file('a.txt')]);
      await pumpEventQueue();
      transfers().answer(sending(0), Answer.beside);
      await pumpEventQueue();
      expect(stages(), [Stage.done]);
      expect(sending(0).path, 'a (3).txt');
      expect(home.at('a (3).txt')!.bytes, [1, 2, 3]);
      expect(home.at('a.txt')!.bytes, [9]);
    });

    test('what cannot be seen, or is a folder, is not replaced', () async {
      home
        ..put('A.txt', bytes: [9])
        ..put('trip');
      transfers().send(family, '', [file('a.txt'), file('trip')]);
      await pumpEventQueue();
      expect(stages(), [Stage.asking, Stage.asking]);
      expect(sending(0).there, isNull);
      expect(sending(1).there!.dir, isTrue);
      transfers()
        ..answer(sending(0), Answer.replace)
        ..answer(sending(1), Answer.replace);
      expect(stages(), [Stage.asking, Stage.asking]);
      transfers().answer(sending(0), Answer.skip);
      expect(transfers().jobs.single.name, 'trip');
    });

    test('one that failed says why, and can be sent again', () async {
      home.trouble = const BackendError('storage');
      transfers().send(family, '', [file('a.txt')]);
      await pumpEventQueue();
      expect(stages(), [Stage.failed]);
      expect(transfers().jobs.single.why!.code, 'storage');
      expect(transfers().loses, isFalse);
      home.trouble = null;
      transfers().again(transfers().jobs.single);
      await pumpEventQueue();
      expect(stages(), [Stage.done]);
      expect(transfers().jobs.single.why, isNull);
    });

    test('one given up is let go of, and makes room', () async {
      home.holds = true;
      transfers().send(family, '', [for (var i = 0; i < 4; i++) file('f$i')]);
      await pumpEventQueue();
      transfers().stopJob(transfers().jobs.first);
      await pumpEventQueue();
      expect(home.sending.first.cancelled, isTrue);
      expect(home.sending, hasLength(4));
      expect(stages().first, Stage.stopped);
      transfers().again(transfers().jobs.first);
      await pumpEventQueue();
      expect(stages().first, Stage.waiting, reason: 'three are going');
    });

    test('its progress is told now and then', () async {
      home.holds = true;
      transfers().send(family, '', [file('a', List.filled(1000, 0))]);
      await pumpEventQueue();
      final told = <int>[];
      transfers().addListener(() => told.add(transfers().jobs.first.moved));
      for (var i = 1; i <= 1000; i++) {
        home.sending.first.moved(i);
      }
      await pumpEventQueue();
      expect(told.length, lessThanOrEqualTo(100));
      expect(told.last, 1000);
    });

    test('nothing is left on its way when the app is stopped', () async {
      home.holds = true;
      transfers().send(family, '', [file('a')]);
      await pumpEventQueue();
      drive.stop();
      expect(home.sending.single.cancelled, isTrue);
      await pumpEventQueue();
    });
  });

  group('fetched', () {
    final whole = [for (var i = 0; i < 30; i++) i];

    test('its bytes are handed over, with its length and kind', () async {
      home.put('a.jpg', bytes: whole);
      await transfers().fetch(family, 'a.jpg', await seen('a.jpg'));
      final (name, type, bytes) = host.saved.single;
      expect((name, type), ('a.jpg', 'image/jpeg'));
      expect(bytes, whole);
      expect(stages(), [Stage.done]);
      expect(waits, isEmpty);
    });

    test('cut off, it goes on from where it was', () async {
      home.put('a', bytes: whole);
      home.cuts.addAll([8, 0, 12]);
      await transfers().fetch(family, 'a', await seen('a'));
      expect(host.saved.single.$3, whole);
      expect(home.asked.where((a) => a.startsWith('get')), [
        'get a 0',
        'get a 8',
        'get a 8',
        'get a 20',
      ]);
      expect(waits, hasLength(3));
      final tags = home.args.where((a) => a.containsKey('offset'));
      expect({for (final a in tags) a['tag']}, hasLength(1));
    });

    test('that brings nothing more is given up after a while', () async {
      home.put('a', bytes: whole);
      home.cuts.addAll([8, ...List.filled(20, 0)]);
      await transfers().fetch(family, 'a', await seen('a'));
      expect(stages(), [Stage.failed]);
      expect(transfers().jobs.single.why!.offline, isTrue);
      expect(waits, hasLength(4));
      expect(waits.last, const Duration(seconds: 10));
      expect(host.saved, isEmpty);
    });

    test('whatever it brings, the patience with it begins anew', () async {
      home.put('a', bytes: whole);
      home.cuts.addAll([8, 0, 0, 0, 4, 0, 0, 0]);
      await transfers().fetch(family, 'a', await seen('a'));
      expect(host.saved.single.$3, whole);
      expect(waits, hasLength(8));
    });

    test('refused, it is not asked for again', () async {
      home.put('a', bytes: whole);
      final item = await seen('a');
      home.trouble = const BackendError('denied');
      await transfers().fetch(family, 'a', item);
      expect(transfers().jobs.single.why!.code, 'denied');
      expect(waits, isEmpty);
    });

    test('changed since it was seen, it is not fetched', () async {
      home.put('a', bytes: whole);
      final item = await seen('a');
      home.put('a', bytes: [1]);
      await transfers().fetch(family, 'a', item);
      expect(transfers().jobs.single.why!.code, 'conflict');
      expect(host.saved, isEmpty);
    });

    test('changed on the way, it is never two files in one', () async {
      home.put('a', bytes: whole);
      final item = await seen('a');
      home.meanwhile = () => home.at('a')!.tag = 9999;
      await transfers().fetch(family, 'a', item);
      expect(transfers().jobs.single.why!.code, 'conflict');
      expect(host.saved, isEmpty);
    });

    test('an empty file is one too', () async {
      home.put('a', bytes: []);
      await transfers().fetch(family, 'a', await seen('a'));
      expect(host.saved.single.$3, isEmpty);
      expect(home.asked.last, 'get a 0', reason: 'whether they may');
    });

    test('nothing is said of one whose place was not chosen', () async {
      host.saves = false;
      home.put('a', bytes: whole);
      await transfers().fetch(family, 'a', await seen('a'));
      expect(transfers().jobs, isEmpty);
      expect(home.asked.where((a) => a.startsWith('get')), isEmpty);
    });

    test('given up, it stops, and may be begun again', () async {
      home.put('a', bytes: whole);
      final item = await seen('a');
      home.meanwhile = () => transfers().stopJob(transfers().jobs.single);
      await transfers().fetch(family, 'a', item);
      expect(stages(), [Stage.stopped]);
      expect(host.saved, isEmpty);
      transfers().again(transfers().jobs.single);
      await pumpEventQueue();
      expect(stages(), [Stage.done]);
      expect(host.saved.single.$3, whole);
    });

    test('begun again before it had stopped, it does not fail', () async {
      final slow = Completer<void>();
      home.put('a', bytes: whole);
      final item = await seen('a');
      home.gate = slow.future;
      final first = transfers().fetch(family, 'a', item);
      await pumpEventQueue();
      final job = transfers().jobs.single;
      transfers().stopJob(job);
      transfers().again(job);
      final stages = <Stage>{};
      transfers().addListener(() => stages.add(job.stage));
      slow.complete();
      await first;
      await pumpEventQueue();
      expect(job.stage, Stage.done);
      expect(stages, isNot(contains(Stage.failed)));
    });

    test('is not fetched twice at once', () async {
      final slow = Completer<void>();
      home.put('a', bytes: whole);
      final item = await seen('a');
      home.gate = slow.future;
      final first = transfers().fetch(family, 'a', item);
      await transfers().fetch(family, 'a', item);
      expect(transfers().jobs, hasLength(1));
      slow.complete();
      await first;
    });

    test('of a text only the first is read', () async {
      home.put('a', bytes: whole);
      final item = await seen('a');
      Fetch fetch() => Fetch(drive.client, 'Family', 'a', item);
      expect(await fetch().first(6), whole.sublist(0, 6));
      expect(await fetch().first(100), whole);
    });
  });

  test('the end is told once, with what became of each', () async {
    final told = <String>[];
    transfers().finished = (jobs) =>
        told.add(jobs.map((j) => j.stage.name).join(' '));
    home.put('b', bytes: []);
    transfers().send(family, '', [file('a'), file('b')]);
    await pumpEventQueue();
    expect(told, ['done asking']);
    transfers().answer(sending(1), Answer.beside);
    await pumpEventQueue();
    expect(told, ['done asking', 'done done']);
    transfers().clear();
    expect(transfers().jobs, isEmpty);
    expect(told, hasLength(2));
  });

  test('the end of one given up is told once, and each time', () async {
    final told = <String>[];
    transfers().finished = (jobs) => told.add(jobs.single.stage.name);
    home.holds = true;
    transfers().send(family, '', [file('a')]);
    await pumpEventQueue();
    for (final times in [1, 2]) {
      transfers().stopJob(sending(0));
      await pumpEventQueue();
      expect(told, List.filled(times, 'stopped'));
      transfers().again(sending(0));
      await pumpEventQueue();
    }
  });
}

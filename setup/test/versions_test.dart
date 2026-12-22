// What an owner decides, against a depot that behaves as the contract says:
// what waits and where it began, choosing a version, and taking that back.

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_pub_setup/versions.dart';

import 'home.dart';

Future<Versions> loaded(Home home) async {
  final v = Versions(Depot(home.depot), 'app', 'kuri-pub');
  await v.load();
  return v;
}

/// Where `version` came from, once it is read.
Future<Origin> origin(Versions v, String version) async {
  for (var turns = 0; turns < 50; turns++) {
    if (v.origin(version) case final known?) return known;
    await Future<void>.delayed(Duration.zero);
  }
  fail('it was never read');
}

List<String> names(List<VersionEntry> of) => [for (final v in of) v.version];

void main() {
  test('what is in use, what waits, and the rest', () async {
    final h = home()
      ..change('1.0+p1', base: '1.0', asked: ['Blue'], person: null);
    final v = await loaded(h);
    expect(v.inUse, '2.0');
    expect(names(v.waiting), ['2.0+p1']);
    expect(names(v.others), ['1.0+p1', '1.0'], reason: 'the newest first');
    expect(v.waiting.single.heldFor, 'ana');
    expect(v.isEarlier('1.0'), isTrue);
    expect(v.isEarlier('1.0+p1'), isFalse);
    final from = await origin(v, '2.0+p1');
    expect(from.asked, ['Make the buttons bigger']);
    expect(from.agent, 'tinker');
    expect(from.made, isNotNull);
    expect(from.from!.inUse, isTrue);
    expect((await origin(v, '1.0')).from, isNull, reason: 'no change');
  });

  test('a change on a change began where the first one did', () async {
    final h = home()
      ..change(
        '2.0+p1+p1',
        base: '2.0+p1',
        asked: ['Make the buttons bigger', 'And blue'],
      );
    final v = await loaded(h);
    final from = (await origin(v, '2.0+p1+p1')).from!;
    expect((from.version, from.inUse), ('2.0', true));
  });

  test('one that began with an older version says which', () async {
    final h = home()..change('1.0+p1', base: '1.0', asked: ['Blue']);
    final v = await loaded(h);
    final from = (await origin(v, '1.0+p1')).from!;
    expect((from.version, from.inUse), ('1.0', false));
    // Once 1.0 is in use, it is no older one any more.
    await v.use('1.0');
    expect((await origin(v, '1.0+p1')).from!.inUse, isTrue);
  });

  test('a change to a change that was kept began with that one', () async {
    final h = home()
      ..change('2.0+p1+p1', base: '2.0+p1', asked: ['Bigger', 'Blue']);
    final v = await loaded(h);
    await v.use('2.0+p1');
    expect(v.inUse, '2.0+p1');
    final from = (await origin(v, '2.0+p1+p1')).from!;
    expect((from.version, from.inUse), ('2.0+p1', true));
    // And when 2.0 is in use again, what that one changed comes with it.
    await v.takeBack();
    final again = (await origin(v, '2.0+p1+p1')).from!;
    expect((again.version, again.inUse), ('2.0+p1', false));
  });

  test('a change whose words cannot be read is there all the same', () async {
    final h = home();
    h.depot.blobs.clear();
    final v = await loaded(h);
    expect((await origin(v, '2.0+p1')).asked, isEmpty);
    expect(names(v.waiting), ['2.0+p1']);
  });

  test('a home that cannot say what was told shows the rest', () async {
    final h = Home()
      ..version('2.0', inUse: true)
      ..change('2.0+p1', base: '2.0', asked: ['Blue'], told: 'Green');
    var v = await loaded(h);
    expect((await origin(v, '2.0+p1')).told!.text, 'Green');
    await origin(v, '2.0');
    expect(h.depot.asked.where((m) => m == 'told'), hasLength(1));
    // Refused, as by an older home or one that takes this page for another.
    h.depot.denied = {'told'};
    v = await loaded(h);
    final from = await origin(v, '2.0+p1');
    expect(from.told, isNull);
    expect(from.asked, ['Blue']);
    // And what was told is there where the rest cannot be read.
    h.depot
      ..denied = {}
      ..blobs.clear();
    v = await loaded(h);
    expect((await origin(v, '2.0+p1')).told!.text, 'Green');
  });

  test('keeping one, and going back', () async {
    final h = home();
    final v = await loaded(h);
    await v.use('2.0+p1');
    expect(h.inUse, '2.0+p1');
    expect(v.inUse, '2.0+p1');
    expect(v.waiting, isEmpty);
    expect((v.moved!.to, v.moved!.from), ('2.0+p1', '2.0'));
    await v.takeBack();
    expect(h.inUse, '2.0');
    expect(v.moved, isNull);
    expect(names(v.others), ['2.0+p1', '1.0'], reason: 'it is everyone\'s now');
  });

  test('an app no device follows yet gets its first version', () async {
    final h = Home()..version('1.0');
    final v = await loaded(h);
    expect(v.inUse, isNull);
    await v.use('1.0');
    expect(h.inUse, '1.0');
    expect(v.moved, isNull, reason: 'there is nothing to go back to');
  });

  test('a choice made on what is no longer so changes nothing', () async {
    final h = home();
    final v = await loaded(h);
    final other = await loaded(h);
    await other.use('1.0');
    await v.use('2.0+p1');
    expect(h.inUse, '1.0');
    expect(v.refused, contains('meanwhile'));
    expect(v.inUse, '1.0', reason: 'it shows how it is now');
  });

  test('going back is refused once someone chose again', () async {
    final h = home();
    final v = await loaded(h);
    await v.use('2.0+p1');
    final other = await loaded(h);
    await other.use('1.0');
    await v.takeBack();
    expect(h.inUse, '1.0');
    expect(v.moved, isNull);
    expect(v.refused, isNotNull);
    v.dismiss();
    expect(v.refused, isNull);
  });

  test('one no longer offered to go back is not, after a refresh', () async {
    final h = home();
    final v = await loaded(h);
    await v.use('2.0+p1');
    await v.load();
    expect(v.moved, isNotNull, reason: 'nobody moved it since');
    await (await loaded(h)).use('1.0');
    await v.load();
    expect(v.moved, isNull);
  });

  test('a choice that got no answer is told, and what is so shown', () async {
    final h = home();
    final v = await loaded(h);
    h.depot.denied = {'set_channel'};
    await v.use('2.0+p1');
    expect(h.inUse, '2.0');
    expect(v.refused, startsWith('Only an owner'));
    expect(v.moving, isFalse);
  });

  test('versions that cannot be read leave what was read', () async {
    final h = home();
    final v = await loaded(h);
    h.depot.failOnce = {'versions'};
    await v.load();
    expect(v.trouble, contains('the disk is full'));
    expect(v.inUse, '2.0');
    await v.load();
    expect(v.trouble, isNull);
  });

  test('two presses are one choice', () async {
    final h = home();
    final v = await loaded(h);
    final first = v.use('2.0+p1');
    await v.use('1.0');
    await first;
    expect(h.inUse, '2.0+p1');
    expect(h.depot.asked.where((m) => m == 'set_channel'), hasLength(1));
  });

  test('what arrives once it is closed is let go', () async {
    final v = await loaded(home());
    v.origin('2.0+p1');
    v.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 5));
  });
}

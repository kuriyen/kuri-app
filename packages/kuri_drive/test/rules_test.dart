// The owners' part of the contract: read from the service's own samples, and
// asked as they are written.

import 'dart:io';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/src/api.dart';
import 'package:kuri_drive/src/rules.dart';
import 'package:kuri_drive/src/rules_strings.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'fake_rules.dart';

Object? golden(String name) =>
    cbor.decode(File('test/golden/$name.cbor').readAsBytesSync()).toObject();

/// Answers each method with a sample, and keeps what it was asked.
class Golden extends FakeRules {
  Golden(this.replies);
  final Map<String, String> replies;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    expect(contract, 'pub-drive/1');
    asked.add(method);
    this.args.add((args! as Map).cast());
    return switch (replies[method]) {
      final sample? => golden(sample),
      null => null,
    };
  }
}

void main() {
  Future<List<Rule>> all(String sample) async {
    final rules = Rules(Golden({'all_places': sample}));
    await rules.read();
    expect(rules.trouble, isNull);
    return rules.all!;
  }

  for (final sample in ['all_places.reply', 'later.all_places.reply']) {
    test('$sample: every place, and who may do what', () async {
      final [mine, films, games, family] = await all(sample);
      expect((mine.name, mine.each, mine.onlyRead), ('我的', true, false));
      expect(mine.look, const Allowed(Group.everyone));
      expect((films.kind, films.folder), ('video', '/media/films'));
      expect(
        (films.onlyRead, films.change),
        (true, const Allowed(Group.nobody)),
      );
      expect(games.closed, 'the folder "games" in /srv is not there');
      expect(family.folder, '/srv/家/family');
      expect(family.change, const Allowed(Group.adults, ['bo']));
      expect((family.closed, family.each, family.tag), (null, false, '4'));
    });
  }

  test('a group of a newer drive is known to be one', () async {
    final [mine, ...] = await all('later.all_places.reply.group');
    expect(mine.look.group, Group.other);
    expect(mine.change.group, Group.everyone);
  });

  test('the same persons in another order are the same', () {
    const one = Allowed(Group.adults, ['bo', 'cy']);
    const other = Allowed(Group.adults, ['cy', 'bo']);
    expect((one, one.hashCode), (other, other.hashCode));
    expect(one, isNot(const Allowed(Group.adults, ['bo'])));
    expect(one, isNot(const Allowed(Group.owners, ['bo', 'cy'])));
  });

  test('the roots, and the folders in one', () async {
    final home = Golden({'roots': 'later.roots.reply'});
    final rules = Rules(home);
    expect(await rules.roots(), ['/srv', '/media/films']);

    for (final sample in ['browse.reply', 'later.browse.reply']) {
      home.replies['browse'] = sample;
      final page = await rules.browse('/srv', '');
      expect(home.args.last, golden('browse.args'));
      expect((page.free, page.place, page.next), (false, null, null));
      expect(
        [for (final f in page.items) (f.name, f.free, f.opens)],
        [
          ('caf\u{fffd}', false, false),
          ('home', false, false),
          ('家', false, true),
          ('照片', true, true),
        ],
      );
    }
    home.replies['browse'] = 'browse.reply.next';
    expect((await rules.browse('/srv', '照片', after: '海')).next, '一月');
    expect(home.args.last, {'root': '/srv', 'dir': '照片', 'after': '海'});
    home.replies['browse'] = 'browse.reply.empty';
    expect((await rules.browse('/srv', '照片/2026')).items, isEmpty);
    home.replies['browse'] = 'browse.reply.place';
    expect((await rules.browse('/srv', '家/family')).place, isNotNull);
  });

  test(
    'a folder is shared, and changed, in the words of the contract',
    () async {
      final home = Golden({
        'all_places': 'all_places.reply',
        'add_place': 'add_place.reply',
        'change_place': 'change_place.reply',
      });
      final rules = Rules(home);
      final made = await rules.add(
        root: '/srv',
        dir: '家/family',
        name: 'Family',
        kind: 'files',
      );
      expect(home.args.last, {
        ...golden('add_place.args')! as Map,
        'kind': 'files',
      });
      expect((made.look, made.tag), (const Allowed(Group.owners), '3'));

      final now = await rules.alter(
        made,
        look: const Allowed(Group.everyone),
        change: const Allowed(Group.adults, ['bo']),
      );
      expect(home.args.last, golden('change_place.args'));
      expect(rules.all!.single, same(now));

      await rules.alter(now, name: 'Ana & Bo', kind: 'music');
      expect(home.args.last, golden('change_place.args.name'));

      await rules.remove(now);
      expect(home.args.last, golden('remove_place.args'));
      expect(rules.all, isEmpty);

      home.replies['add_place'] = 'add_place.reply.each';
      final mine = await rules.add(
        root: '/srv',
        dir: 'home',
        name: '我的',
        kind: 'files',
        each: true,
        look: const Allowed(Group.everyone),
        change: const Allowed(Group.everyone),
      );
      expect(home.args.last, golden('add_place.args.each'));
      expect(mine.each, isTrue);
    },
  );

  test('every refusal the service has is told in words', () {
    final codes = {
      for (final fault in golden('faults')! as List)
        if (fault case {'code': 'app', 'message': final String said})
          said.substring(0, said.indexOf(':')),
    };
    expect(codes, contains('not_apart'));
    // The first two are of files, and an owner says nothing of files here.
    for (final code in codes.difference({'bad_range', 'size_mismatch'})) {
      for (final words in [RulesStrings.en, RulesStrings.zh]) {
        expect(words.troubles, contains(code));
      }
    }
  });

  test('which of the places are one\'s own', () async {
    for (final sample in ['places.reply', 'later.places.reply']) {
      final places = await DriveClient(Golden({'places': sample})).places();
      expect(
        [
          for (final p in places)
            if (p.own) p.name,
        ],
        ['我的'],
      );
      expect(places, hasLength(6));
    }
  });

  test('an answer that is not the contract\'s says so', () async {
    final rules = Rules(Golden({'all_places': 'roots.reply'}));
    await rules.read();
    expect(rules.trouble?.code, 'bad_answer');
    expect(rules.all, isNull);
  });

  group('what there is now is read again', () {
    late FakeRules home;
    late Rules rules;

    setUp(() async {
      home = FakeRules()..share('Family');
      rules = Rules(home);
      await rules.read();
    });

    test('when a change was refused for another owner\'s', () async {
      final was = rules.all!.single;
      home.elsewhere('Family', {'name': 'All of us'});
      await expectLater(
        rules.alter(was, name: 'Us'),
        throwsA(isA<BackendError>().having((e) => e.code, 'code', 'conflict')),
      );
      expect(rules.all!.single.name, 'All of us');
    });

    test('when the answer to a change was lost', () async {
      home.loses = true;
      await expectLater(
        rules.remove(rules.all!.single),
        throwsA(isA<BackendError>()),
      );
      expect(rules.all, isEmpty);
    });

    test('and never puts back what was changed meanwhile', () async {
      final was = rules.all!.single;
      final slow = Future<void>.delayed(const Duration(milliseconds: 20));
      home.gate = slow;
      final reading = rules.read();
      home.gate = null;
      // The answer on its way is from before.
      final late = home.places.toList();
      await rules.alter(was, name: 'Us');
      home.places
        ..clear()
        ..addAll(late);
      await reading;
      expect(rules.all!.single.name, 'Us');
    });
  });
}

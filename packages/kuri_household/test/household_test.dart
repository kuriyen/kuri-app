// The contract: every sample of the service's own is read, and everything is
// asked as it is written there.

import 'dart:async';
import 'dart:io';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_household/src/code.dart';
import 'package:kuri_household/src/doing.dart';
import 'package:kuri_household/src/household.dart';
import 'package:kuri_household/src/strings.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'fake_home.dart';

Object? golden(String name) =>
    cbor.decode(File('test/golden/$name.cbor').readAsBytesSync()).toObject();

/// Answers with samples, and keeps what it was asked.
class Golden implements Backend {
  Golden([this.replies = const {}]);
  final Map<String, String> replies;
  final asked = <(String, Object?)>[];

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    expect(contract, 'pub-setup/1');
    asked.add((method, args));
    return golden(replies[method] ?? '$method.reply');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<Home> read(String sample) async {
    final household = Household(Golden({'household': sample}));
    await household.read();
    expect(household.trouble, isNull, reason: sample);
    return household.now!;
  }

  for (final sample in ['household.reply', 'later.household.reply']) {
    test('$sample: everyone, and what the home runs', () async {
      final now = await read(sample);
      expect((now.number, now.done, now.settled), (27, 24, false));
      final [ana, bo, cy] = now.persons;
      expect((ana.name, ana.called), ('ana', 'Ana Sørensen'));
      expect((ana.owner, ana.minor), (true, false));
      expect(ana.services, ['library']);
      expect([for (final a in ana.agents) a.called], ["Ana's helper", 'notes']);
      expect(
        [for (final d in ana.devices) (d.role, d.agent)],
        [
          (Role.app, null),
          (Role.setup, null),
          (Role.agent, 'tinker'),
          (Role.agent, 'helper'),
        ],
      );
      expect((bo.called, bo.display), ('bo', null));
      expect([for (final d in bo.devices) d.paired], [true, false]);
      expect(
        [for (final t in bo.tickets) (t.role, t.agent)],
        [(Role.agent, 'tinker'), (Role.page, null)],
      );
      expect(bo.tickets.first.expires.toUtc(), DateTime.utc(2026, 1, 1, 8, 10));
      expect((cy.minor, cy.owner), (true, false));

      final drive = now.service('drive')!;
      expect((drive.added, drive.runs, drive.given), (true, false, true));
      expect(drive.why, startsWith('/srv/drive: no such folder\n'));
      expect(now.service('chat')!.added, isFalse);
      expect(now.service('tinker')!.given, isFalse);
      expect(now.pages[Role.page], ['https://pub.example', 'https://pub.home']);
      final [forget, start] = now.waiting;
      expect((forget.to, forget.person), (Owed.forget, 'cy'));
      expect((start.to, start.person), (Owed.start, null));
      expect(now.trouble, isNull);
    });
  }

  test('a role and a debt of a newer setup are known to be some', () async {
    final role = await read('later.household.reply.role');
    expect(role.persons.first.devices.first.role, Role.other);
    final to = await read('later.household.reply.to');
    expect(to.waiting.first.to, Owed.other);
    for (final words in [HouseholdStrings.en, HouseholdStrings.zh]) {
      expect(words.waits(to.waiting.first, to), isNot(contains('null')));
      expect(words.roles.keys, unorderedEquals(Role.values));
    }
  });

  test('what a service needs before it is of use', () async {
    final needs = await read('household.reply.needs');
    final (what, detail) = needs.service('library')!.needs!;
    expect(what, Lacks.library);
    expect(detail, contains('no library'));
    expect(
      [
        for (final s in needs.services)
          if (s.needs != null) s.name,
      ],
      ['library'],
    );
    for (final words in [HouseholdStrings.en, HouseholdStrings.zh]) {
      expect(words.lacks.keys, unorderedEquals(Lacks.values));
    }
  });

  test('a home at its start, and one that is stuck', () async {
    final first = await read('household.reply.first');
    expect(first.persons, isEmpty);
    expect(first.settled, isTrue);
    expect(first.pages[Role.preview], isEmpty);
    final stuck = await read('household.reply.trouble');
    expect(stuck.trouble, contains('did not answer'));
    expect(stuck.waiting.first.why, isNull);
  });

  test('every change is asked as the contract has it', () async {
    final home = Golden();
    final to = Household(home);
    final asked = <String, Future<void> Function()>{
      'add_person.args.owner': () =>
          to.addPerson('ana', minor: false, owner: true),
      'set_minor.args': () => to.setMinor('cy', true),
      'set_minor.args.adult': () => to.setMinor('cy', false),
      'set_owner.args': () => to.setOwner('bo', true),
      'set_owner.args.no': () => to.setOwner('bo', false),
      'set_display.args.none': () => to.setDisplay('bo', null),
      'pair.args': () => to.pair('bo', Role.app),
      'pair.args.page': () =>
          to.pair('bo', Role.page, origin: 'https://pub.home'),
      'pair.args.agent': () => to.pair('bo', Role.agent, agent: 'tinker'),
      'pair.args.agent.own': () => to.pair('ana', Role.agent, agent: 'notes'),
    };
    for (final MapEntry(key: sample, value: ask) in asked.entries) {
      final args = golden(sample)! as Map;
      home.asked.clear();
      await ask();
      final (method, said) = home.asked.first;
      expect(method, sample.split('.').first);
      expect(said, args, reason: sample);
      expect(home.asked.last.$1, 'household');
    }
    // Those whose arguments are names alone, with the names of the samples.
    final names = <String, Future<void> Function(List<String> names)>{
      'set_display': (n) => to.setDisplay(n[0], n[1]),
      'remove_person': (n) => to.removePerson(n[0]),
      'add_agent': (n) => to.addAgent(n[0], n[1]),
      'remove_agent': (n) => to.removeAgent(n[0]),
      'add_service': (n) => to.addService(n[0]),
      'remove_service': (n) => to.removeService(n[0]),
      'give': (n) => to.give(n[0], n[1]),
      'take_back': (n) => to.takeBack(n[0], n[1]),
      'withdraw': (n) => to.withdraw(n[0]),
      'unpair': (n) => to.unpair(n[0]),
    };
    for (final MapEntry(key: method, value: ask) in names.entries) {
      final args = golden('$method.args')! as Map;
      home.asked.clear();
      await ask([for (final v in args.values) v! as String]);
      expect(home.asked.first.$2, args, reason: method);
    }
  });

  test('every answer to a change is read, and a later one', () async {
    for (final file in Directory('test/golden').listSync()) {
      final name = file.uri.pathSegments.last;
      final said = RegExp(
        r'^(later\.)?([a-z_]+)\.reply(\.[a-z]+)*\.cbor$',
      ).firstMatch(name);
      final method = said?[2];
      if (method == null ||
          const {'household', 'apps', 'look_ticket'}.contains(method)) {
        continue;
      }
      final to = Household(
        Golden({method: name.substring(0, name.length - '.cbor'.length)}),
      );
      if (method == 'pair') {
        final issued = await to.pair('bo', Role.page);
        expect(issued.ticket, startsWith('KURI-LINK:'));
        expect(issued.link, name.contains('.page') ? isNotNull : anything);
      } else {
        // Any will do: each reads the same answer.
        await switch (method) {
          'add_person' => to.addPerson('x', minor: true, owner: false),
          'remove_person' => to.removePerson('x'),
          'set_minor' => to.setMinor('x', true),
          'set_owner' => to.setOwner('x', true),
          'set_display' => to.setDisplay('x', 'X'),
          'add_agent' => to.addAgent('x', 'y'),
          'remove_agent' => to.removeAgent('y'),
          'add_service' => to.addService('y'),
          'remove_service' => to.removeService('y'),
          'give' => to.give('x', 'y'),
          'take_back' => to.takeBack('x', 'y'),
          'withdraw' => to.withdraw('t'),
          'unpair' => to.unpair('d'),
          _ => fail('$method is not asked here'),
        };
      }
    }
  });

  test('every refusal of the contract has words', () {
    for (final sample in ['faults', 'later.faults']) {
      for (final fault in golden(sample)! as List) {
        final said = (fault as Map)['message'] as String;
        final at = said.indexOf(': ');
        if (fault['code'] != 'app' || at < 0) continue;
        final e = BackendError(
          said.substring(0, at),
          message: said.substring(at + 2),
        );
        for (final words in [HouseholdStrings.en, HouseholdStrings.zh]) {
          if (e.code == 'quota_exceeded') {
            expect(words.why(e), words.trouble);
          } else if (!isLost(e)) {
            expect(words.why(e), isNot(words.trouble), reason: e.code);
          }
        }
      }
    }
    final not = HouseholdStrings.en.why(
      const BackendError('not_started', message: '/srv/x: is not there'),
    );
    expect(not, endsWith('/srv/x: is not there'));
  });

  test('what is lost is not what is refused', () {
    expect(isLost(const BackendError('unreachable', offline: true)), isTrue);
    expect(isLost(const BackendError('unanswered')), isTrue);
    expect(isLost(const BackendError('unavailable', offline: true)), isFalse);
    expect(isLost(const BackendError('storage')), isFalse);
  });

  test('an answer that is none says nothing of what it held', () async {
    final home = family()..pages = {};
    final household = Household(home);
    await household.read();
    expect(household.trouble!.code, 'bad_answer');
    expect(household.now, isNull);
  });

  test(
    'a need that is not told as one is no service that lacks nothing',
    () async {
      final home = family()
        ..services.add({...service('disk'), 'needs': 'library'});
      final household = Household(home);
      await household.read();
      expect(household.trouble!.code, 'bad_answer');
      expect(household.now, isNull);
    },
  );

  test('a change is read back after it, not from an answer before', () async {
    final home = family();
    final household = Household(home);
    final hold = Completer<void>();
    home.holds['household'] = hold.future;
    final before = household.read();
    final change = household.setOwner('bo', true);
    await pumpEventQueue();
    home.holds.clear();
    hold.complete();
    await Future.wait([before, change]);
    expect(household.now!.person('bo')!.owner, isTrue);
    expect(
      [for (final a in home.asked) a.$1],
      ['household', 'set_owner', 'household'],
    );
  });

  test('names, and what people are called', () {
    for (final good in ['a', '0', 'a-b-', 'x' * 64]) {
      expect(isName(good), isTrue, reason: good);
    }
    for (final bad in ['', '-a', 'A', 'a b', 'é', 'a\n', 'x' * 65]) {
      expect(isName(bad), isFalse, reason: bad);
    }
    expect(isCalled('家 🎈' * 21), isTrue);
    expect(isCalled('x' * 65), isFalse);
    expect(isCalled('a\nb'), isFalse);
  });

  test('a code holds the longest ticket there is', () {
    final issued = golden('pair.reply.page')! as Map;
    final image = squaresOf(issued['link'] as String);
    // More, and a phone could not tell them apart at this size.
    expect(image.moduleCount, lessThan(90));
    // The three corners a camera looks for.
    final last = image.moduleCount - 1;
    for (final (row, col) in [(0, 0), (0, last), (last, 0)]) {
      expect(image.isDark(row, col), isTrue);
    }
  });
}

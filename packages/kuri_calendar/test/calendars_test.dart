import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_calendar/src/api.dart';
import 'package:kuri_calendar/src/calendars.dart';
import 'package:kuri_calendar/src/calendar_page.dart' show tellingOf;
import 'package:kuri_calendar/src/coming.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/free.dart';
import 'package:kuri_calendar/src/strings.dart';
import 'package:kuri_calendar/src/when.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import 'fake_calendar.dart';

final day = Day(2026, 12, 24);

/// How a shell may say that it does not know yet who is here.
const _unnamed = [
  ('of whom nothing is said', null),
  ('for whom one stands in', Dot(id: 'home', name: '', standsIn: true)),
];

Future<void> quiet([int ms = 0]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late FakeCalendars all;
  late FakeHost host;
  late Calendars calendars;
  late FakeCalendarBackend ana;

  setUp(() {
    all = FakeCalendars(['ana', 'bo', 'cy']);
    host = FakeHost();
    ana = all.at('ana');
  });

  Future<Calendars> open({DateTime? now}) async {
    calendars = Calendars(
      Shell(who: FakeHousehold('ana'), backend: ana, host: host),
      now: () => now ?? DateTime(2026, 12, 24, 8),
    )..start();
    addTearDown(calendars.stop);
    await quiet();
    return calendars;
  }

  Future<List<String>> titles([Day? first, Day? last]) async {
    final sheet = calendars.open(first ?? day, last ?? first ?? day);
    await quiet();
    return [for (final t in sheet.times!) t.brief?.title ?? 'busy'];
  }

  test('what is on, once, and read again as it changes', () async {
    all.on('ana', day, 9, 'Stand-up');
    await open();
    expect(await titles(), ['Stand-up']);
    all.on('bo', day, 11, 'Tiles', guests: ['ana']);
    await quiet();
    expect(await titles(), ['Stand-up', 'Tiles']);
    final asked = ana.count('calendar.between');
    expect(await titles(), hasLength(2));
    expect(
      ana.count('calendar.between'),
      asked,
      reason: 'nothing changed since',
    );
  });

  test('all pages of it', () async {
    all.perPage = 2;
    for (var n = 0; n < 5; n++) {
      all.on('ana', day, 9 + n, '$n');
    }
    await open();
    expect(await titles(), ['0', '1', '2', '3', '4']);
  });

  test('a calendar that is hidden is not asked for, and stays so', () async {
    all
      ..on('ana', day, 9, 'Mine')
      ..on('ana', day, 10, 'Choir', calendar: all.make('ana', 'Family'));
    await open();
    expect(await titles(), ['Mine', 'Choir']);
    final family = calendars.mine.last;
    calendars.show(family.id, false);
    await quiet();
    expect(await titles(), ['Mine']);
    calendars.stop();
    await open();
    expect(calendars.shows(family.id), isFalse);
    expect(await titles(), ['Mine']);
    calendars.show(calendars.own!.id, false);
    await quiet();
    expect(await titles(), isEmpty, reason: 'none is asked for, not all');
  });

  test('someone else’s own, when they are busy', () async {
    all.on('bo', day, 9, 'Secret');
    await open();
    expect(await titles(), isEmpty);
    expect(calendars.lookAt('bo', true), isTrue);
    await quiet();
    expect(await titles(), ['busy']);
    expect(calendars.beside.single.level, Level.busy);
    all.calendars[ownOf('bo')]!.everyone = null;
    all.tell();
    await quiet();
    expect(await titles(), isEmpty, reason: 'not shown any more');
    calendars.lookAt('bo', false);
    await quiet();
    expect(calendars.beside, isEmpty);
  });

  test('no more are looked at than may be, once they are named', () async {
    final who = _Later(_unnamed.first.$2);
    calendars = Calendars(
      Shell(who: who, backend: ana, host: host),
      now: () => DateTime(2026, 12, 24, 8),
    )..start();
    addTearDown(calendars.stop);
    await quiet();
    expect(calendars.lookAt('bo', true), isTrue);
    final many = [for (var n = 0; n < maxDots; n++) 'dot$n'];
    host.store
      ..clear()
      ..['shown'] = jsonEncode({
        'beside': many,
        'hidden': <String>[],
        'colours': <String, int>{},
      });
    who.come();
    await quiet(10);
    // Whoever shows no calendar is not looked at after that.
    final looked = [
      for (final (_, args) in ana.asked)
        if (args['of'] case final List<Object?> of) of,
    ];
    expect(looked.last, many);
  });

  for (final (what, before) in _unnamed) {
    test('what they keep is read once they are named, $what', () async {
      final family = all.make('ana', 'Family');
      all.on('bo', day, 9, 'Secret');
      final who = _Later(before);
      calendars = Calendars(
        Shell(who: who, backend: ana, host: host),
        now: () => DateTime(2026, 12, 24, 8),
      )..start();
      addTearDown(calendars.stop);
      await quiet();
      calendars.paint(family, 3);
      expect(calendars.shows(ownOf('ana')), isTrue);
      await quiet();
      // From here on it is kept under their name.
      host.store
        ..clear()
        ..['shown'] =
            '{"beside":["bo"],"hidden":["${ownOf('ana')}"],'
            '"colours":{"$family":1,"${ownOf('ana')}":5}}';
      who.come();
      // Before it was read again, too.
      calendars.show(family, false);
      await quiet(10);
      void asKept() {
        expect(calendars.shows(ownOf('ana')), isFalse);
        expect(calendars.colourOf(ownOf('ana')), 5);
        expect(calendars.colourOf(family), 3, reason: 'changed since');
        expect(calendars.shows(family), isFalse, reason: 'changed since');
        expect(calendars.beside.single.owner, 'bo');
      }

      asKept();
      calendars.stop();
      await open();
      asKept();
    });
  }

  test('one’s own is found though a colleague’s is shown no more', () async {
    all.on('ana', day, 9, 'Mine');
    await open();
    calendars.lookAt('bo', true);
    await quiet();
    expect(calendars.beside, hasLength(1));
    // Not told of yet.
    all.calendars[ownOf('bo')]!.everyone = null;
    final event = await calendars.client.get(ownOf('ana'), 'e1');
    expect((await calendars.timeOf(event))?.brief?.title, 'Mine');
  });

  test('when it is here, whatever else is hidden, gone or far off', () async {
    final family = all.make('bo', 'Family');
    all.calendars[family]!.shared['ana'] = Level.read;
    all.add(
      'ana',
      Plan(
        What(
          when: Timed(
            Wall(day, 20 * 60),
            Wall(day, 21 * 60),
            'America/New_York',
          ),
          title: 'Call',
        ),
      ),
    );
    // Asked before it is known which calendars there are.
    calendars = Calendars(
      Shell(who: FakeHousehold('ana'), backend: ana, host: host),
      now: () => DateTime(2026, 12, 24, 8),
    )..start();
    addTearDown(calendars.stop);
    final event = await calendars.client.get(ownOf('ana'), 'e2');
    final time = await calendars.timeOf(event);
    expect('${time!.spans.$1}', '2026-12-25');
    for (final c in [...calendars.mine]) {
      calendars.show(c.id, false);
    }
    // Not told of yet.
    all.calendars.remove(family);
    expect((await calendars.timeOf(event))?.spans.$1, time.spans.$1);
    final asked = ana.last('calendar.between');
    expect((asked['first'], asked['last']), ('2026-12-22', '2026-12-26'));
  });

  test('who shows theirs no more is not looked at, and can be again', () async {
    await open();
    calendars.lookAt('bo', true);
    await quiet();
    all.calendars[ownOf('bo')]!.everyone = null;
    all.tell();
    await quiet();
    expect(calendars.looksAt('bo'), isFalse);
    all.calendars[ownOf('bo')]!.everyone = Level.busy;
    calendars.lookAt('bo', true);
    await quiet();
    expect(calendars.beside.single.owner, 'bo');
  });

  test('one that goes while it is asked for', () async {
    final family = all.make('bo', 'Family');
    all.calendars[family]!.shared['ana'] = Level.read;
    all.on('ana', day, 9, 'Mine');
    await open();
    expect(await titles(), ['Mine']);
    // Gone, and not told of yet.
    all.calendars.remove(family);
    final sheet = calendars.open(day.plus(1), day.plus(1));
    await quiet();
    expect(sheet.trouble?.code, 'not_found');
    await quiet(1100);
    expect(sheet.times, isEmpty);
    expect(sheet.trouble, isNull);
  });

  test('told that it was put back from a copy, it begins again', () async {
    await open();
    ana.end('resume_expired');
    await quiet();
    expect(calendars.trouble, isNull);
    expect(ana.following, 1);
    // Once more with nothing told since, it is not asked at once.
    ana.end('resume_expired');
    await quiet();
    expect(ana.following, 0);
    await quiet(1100);
    expect(ana.following, 1);
    ana.end('too_many_streams');
    await quiet();
    expect(calendars.trouble?.code, 'too_many_streams');
    calendars.look();
    await quiet();
    expect(calendars.trouble, isNull);
  });

  group('changed by the person', () {
    const weekly = Repeat(Every.week, weekdays: [2, 4], count: 10);
    late FakeEvent event;

    Future<EventView> seen([Day? on]) async {
      await open();
      return calendars.client.get(ownOf('ana'), event.id, on: on);
    }

    setUp(() {
      // Tuesdays and Thursdays from the 22nd on.
      event = all.on(
        'ana',
        Day(2026, 12, 22),
        9,
        'Stand-up',
        repeat: weekly,
        guests: ['bo'],
      );
    });

    What later(What what, int minutes) =>
        what.copy(when: (what.when as Timed).plus(minutes));

    test('all of them an hour later, from the first on', () async {
      final e = await seen(day);
      final to = eventOf(
        e,
        e.what,
        later(e.what, 60),
        scope: Scope.all,
        on: day,
      );
      expect('${(to.what.when as Timed).start}', '2026-12-22T10:00:00');
      expect(to.repeat, weekly);
      expect(to.guests, ['bo']);
    });

    test('all of them a day later, and their days of the week', () async {
      final e = await seen(Day(2026, 12, 22));
      final to = eventOf(
        e,
        e.what,
        later(e.what, minutesOfDay),
        scope: Scope.all,
        on: Day(2026, 12, 22),
      );
      expect('${to.what.when.first}', '2026-12-23');
      expect(to.repeat!.weekdays, [3, 4]);
      await calendars.change(e, to, id: 'c1');
      expect(event.plan.repeat!.weekdays, [3, 4]);
    });

    test('all of them a day later, by another than the first', () async {
      final e = await seen(day);
      final to = eventOf(
        e,
        e.what,
        later(e.what, minutesOfDay),
        scope: Scope.all,
        on: day,
      );
      expect('${to.what.when.first}', '2026-12-22', reason: 'it is as it was');
      expect(to.repeat!.weekdays, [2, 5]);
    });

    test('from one on, those before counted off', () async {
      final e = await seen(Day(2026, 12, 29));
      final to = eventOf(
        e,
        e.what,
        e.what.copy(title: 'Shorter'),
        scope: Scope.from,
        on: Day(2026, 12, 29),
      );
      expect('${to.what.when.first}', '2026-12-29');
      expect(to.repeat!.count, 8);
      final done = await calendars.change(
        e,
        to,
        id: 'c1',
        scope: Scope.from,
        on: Day(2026, 12, 29),
      );
      expect(done!.id, 'c1');
      expect('${event.plan.repeat!.last}', '2026-12-28');
    });

    test(
      'one that is on another day alone leaves the others on theirs',
      () async {
        // The one of Thursday is on Friday.
        event.once[day] = event.plan.what.copy(
          when: event.plan.what.when.plusDays(
            day.plus(1).since(event.plan.what.when.first),
          ),
        );
        final e = await seen(day);
        expect('${e.what.when.first}', '2026-12-25');
        final hour = later(e.what, 60);
        var to = eventOf(e, e.what, hour, scope: Scope.all, on: day);
        expect('${(to.what.when as Timed).start}', '2026-12-22T10:00:00');
        expect(to.repeat, weekly);
        for (final now in [hour, e.what.copy(title: 'Shorter')]) {
          to = eventOf(e, e.what, now, scope: Scope.from, on: day);
          expect('${to.what.when.first}', '2026-12-24');
          expect(to.repeat!.weekdays, [2, 4]);
        }
        // Put on yet another day, they go there too.
        final on = later(e.what, minutesOfDay);
        to = eventOf(e, e.what, on, scope: Scope.from, on: day);
        expect('${to.what.when.first}', '2026-12-26');
        expect(to.repeat!.weekdays, [2, 6]);
      },
    );

    test('only what they changed, on top of what others did', () async {
      final before = await seen(day);
      all.at('ana');
      event
        ..plan = Plan(
          event.plan.what.copy(place: 'Kitchen'),
          repeat: event.plan.repeat,
          guests: event.plan.guests,
        )
        ..version = 2;
      final now = await calendars.client.get(ownOf('ana'), event.id, on: day);
      final to = eventOf(
        now,
        before.what,
        before.what.copy(title: 'Shorter'),
        scope: Scope.all,
        on: day,
      );
      expect((to.what.title, to.what.place), ('Shorter', 'Kitchen'));
    });

    test('another way to repeat begins on a day that it has', () async {
      final e = await seen(day);
      final to = eventOf(
        e,
        e.what,
        e.what,
        scope: Scope.all,
        on: day,
        repeat: const Repeat(Every.week, weekdays: [4]),
      );
      expect('${to.what.when.first}', '2026-12-24');
      await calendars.change(e, to, id: 'c1');
      expect(
        eventOf(
          e,
          e.what,
          e.what,
          scope: Scope.all,
          on: day,
          once: true,
        ).repeat,
        isNull,
      );
    });
  });

  test('busy then, for sure or not, but for the event itself', () {
    final nine = DateTime(2026, 12, 24, 9), ten = DateTime(2026, 12, 24, 10);
    final busy = [(start: nine, end: ten, sure: false)];
    expect(busyAt(busy, nine, ten), isFalse);
    expect(
      busyAt([...busy, (start: nine, end: ten, sure: true)], nine, ten),
      isTrue,
    );
    expect(busyAt(busy, ten, DateTime(2026, 12, 24, 11)), isNull);
    expect(busyAt(busy, nine, ten, but: (nine, ten)), isNull);
    expect(
      nextFree([busy], Wall(day, 9 * 60 + 30), 60, but: (nine, ten)),
      Wall(day, 9 * 60 + 30),
    );
  });

  test('the next time that all are free', () {
    // A Friday: the rest of the day is taken, and so is Monday until 10:15.
    final friday = Day(2026, 12, 25);
    final busy = [
      (
        start: friday.start,
        end: localOf(Wall(Day(2026, 12, 28), 10 * 60 + 15)),
        sure: true,
      ),
    ];
    expect(
      nextFree([busy, const []], Wall(friday, 9 * 60), 60),
      Wall(Day(2026, 12, 28), 10 * 60 + 30),
    );
    expect(
      nextFree(const [], Wall(friday, 17 * 60 + 10), 60),
      Wall(Day(2026, 12, 28), 9 * 60),
      reason: 'it would end after 18',
    );
    expect(nextFree(const [], Wall(friday, 0), 10 * 60), isNull);
  });

  group('told of', () {
    late Coming coming;
    var now = DateTime(2026, 12, 24, 8);

    Future<void> watch() async {
      calendars = Calendars(
        Shell(who: FakeHousehold('ana'), backend: ana, host: host),
        now: () => now,
      );
      coming = Coming(
        calendars,
        telling: tellingOf(CalendarStrings.en, calendars),
      );
      calendars.start();
      addTearDown(() {
        coming.stop();
        calendars.stop();
      });
      await quiet(20);
    }

    setUp(() => now = DateTime(2026, 12, 24, 8));

    test('what fell due while the page was shut, if it is to come', () async {
      host.store['reminded'] =
          '${DateTime(2026, 12, 24, 7).millisecondsSinceEpoch}';
      host.seen.value = false;
      all
        ..on('ana', day, 9, 'Soon', remind: [90])
        ..on('ana', day, 7, 'Began', remind: [0, 30])
        ..on('ana', day, 10, 'Told before', remind: [24 * 60])
        ..on('ana', day, 11, 'Later', remind: [15]);
      await watch();
      expect([for (final n in host.notices.values) n.title], ['Soon']);
      expect(host.notices.values.single.body, contains('In 1 hour'));
      expect(host.notices.values.single.place, startsWith('e/own_ana/'));
    });

    test('at the moment, on the page if it is seen; not if declined', () async {
      final soon = now.add(const Duration(milliseconds: 1200));
      all.on('ana', day, 9, 'Mine', remind: [60]);
      final no = all.on('bo', day, 9, 'No', guests: ['ana'], remind: [60]);
      no.answers['ana'] = Reply.no;
      now = now.subtract(const Duration(milliseconds: 100));
      await watch();
      expect(coming.reminded, isEmpty);
      now = soon;
      await quiet(250);
      expect([for (final t in coming.reminded) t.brief!.title], ['Mine']);
      expect(host.notices, isEmpty);
      coming.dismiss(coming.reminded.single);
      expect(coming.reminded, isEmpty);
    });

    test('what began long ago is not told of as beginning now', () async {
      host.store['reminded'] =
          '${DateTime(2026, 12, 24, 1).millisecondsSinceEpoch}';
      host.seen.value = false;
      all
        ..on('ana', day, 2, 'Began', remind: [0])
        ..on('ana', day, 8, 'Now', remind: [0]);
      await watch();
      expect([for (final n in host.notices.values) n.title], ['Now']);
    });

    for (final (what, before) in _unnamed) {
      test(
        'of nobody’s calendars before it is known who is here, $what',
        () async {
          final who = _Later(before);
          calendars = Calendars(
            Shell(who: who, backend: ana, host: host),
            now: () => now,
          );
          coming = Coming(
            calendars,
            telling: tellingOf(CalendarStrings.en, calendars),
          );
          calendars.start();
          addTearDown(() {
            coming.stop();
            calendars.stop();
          });
          all.on('bo', day, 11, 'Tiles', guests: ['ana']);
          await quiet(20);
          expect(ana.count('calendar.between'), 0);
          expect(coming.unanswered, isEmpty);
          who.come();
          await quiet(20);
          expect(
            [for (final t in coming.unanswered) t.brief!.title],
            ['Tiles'],
          );
        },
      );
    }

    for (final (what, before) in _unnamed) {
      test(
        'late, who is here is told what they missed, and no more, $what',
        () async {
          host
            ..seen.value = false
            ..store['reminded'] =
                '${DateTime(2026, 12, 24, 7).millisecondsSinceEpoch}';
          all
            ..on('ana', day, 9, 'Soon', remind: [90])
            ..on('bo', day, 11, 'Tiles', guests: ['ana']);
          final who = _Later(before);
          calendars = Calendars(
            Shell(who: who, backend: ana, host: host),
            now: () => now,
          );
          coming = Coming(
            calendars,
            telling: tellingOf(CalendarStrings.en, calendars),
          );
          calendars.start();
          addTearDown(() {
            coming.stop();
            calendars.stop();
          });
          await quiet(20);
          who.come();
          await quiet(20);
          expect([for (final n in host.notices.values) n.title], ['Soon']);
          expect(host.count, 1);
        },
      );
    }

    test('put off or declined, it is not said to be soon', () async {
      host.store['reminded'] =
          '${DateTime(2026, 12, 24, 7).millisecondsSinceEpoch}';
      final off = all.on('ana', day, 9, 'Off', remind: [90]);
      final no = all.on('bo', day, 9, 'No', guests: ['ana'], remind: [90]);
      final kept = all.on('ana', day, 9, 'Kept', remind: [90]);
      await watch();
      expect(coming.reminded, hasLength(3));
      off.plan = Plan(
        off.plan.what.copy(when: (off.plan.what.when as Timed).plus(300)),
      );
      no.answers['ana'] = Reply.no;
      kept.plan = Plan(kept.plan.what.copy(title: 'Now so'));
      all.tell(list: false);
      await quiet(1100);
      expect([for (final t in coming.reminded) t.brief!.title], ['Now so']);
    });

    test('what one is invited to, until it is answered', () async {
      host.seen.value = false;
      all.on('bo', day, 11, 'Old', guests: ['ana']);
      await watch();
      expect(host.count, 1);
      expect(host.notices, isEmpty, reason: 'it was there before');
      final event = all.on(
        'bo',
        day,
        12,
        'Lunch',
        guests: ['ana'],
        repeat: const Repeat(Every.day),
      );
      await quiet(1100);
      expect(host.count, 2, reason: 'all its times are one');
      expect(host.notices.values.single.title, 'Bo invites you');
      final seen = await calendars.client.get(ownOf('bo'), event.id);
      await calendars.answer(seen, Reply.yes, id: 'a1');
      await quiet(1100);
      expect(host.count, 1);
      expect([for (final t in coming.unanswered) t.brief!.title], ['Old']);
    });
  });
}

/// It is not known who is here, until they [come].
class _Later implements Who {
  _Later([this._before]);

  /// Who stands in for them until then.
  final Dot? _before;
  final _all = FakeHousehold('ana');
  final _changes = StreamController<Dot?>.broadcast();
  bool _here = false;

  void come() {
    _here = true;
    _changes.add(me);
  }

  @override
  Dot? get me => _here ? _all.me : _before;

  @override
  Stream<Dot?> get changes => _changes.stream;

  @override
  dynamic noSuchMethod(Invocation asked) => switch (asked.memberName) {
    #named => _all.named(asked.positionalArguments.single as Iterable<String>),
    _ => super.noSuchMethod(asked),
  };
}

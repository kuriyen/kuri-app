// The contract: every sample of the service's own is read, and everything is
// asked as it is written there.

import 'dart:io';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_calendar/src/api.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/strings.dart';
import 'package:kuri_calendar/src/when.dart';
import 'package:kuri_shell/kuri_shell.dart';

const own = 'own_ana';
const made = 'made_c564d6ea4cdebf064ebac243faa4d071';
const zone = 'Asia/Shanghai';

final monday = Day(2026, 1, 5);
final sunday = Day(2026, 1, 11);

/// The samples that were looked at.
final read = <String>{};

Object? golden(String name) {
  read.add(name);
  final bytes = File('test/golden/$name.cbor').readAsBytesSync();
  return cbor.decode(bytes).toObject();
}

/// Answers with a sample, and keeps what it was asked.
class Golden implements Backend {
  Golden(this.reply);
  final String reply;
  late String method;
  late Map<Object?, Object?> args;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    expect(contract, 'calendar/1');
    this.method = method;
    this.args = args! as Map;
    return golden(reply);
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    expect((contract, method, args), ('calendar/1', 'calendar.follow', null));
    final said = {...golden(reply)! as Map<Object?, Object?>};
    final kind = said.remove('event')! as String;
    return Stream.value(
      Event(resume: '${said.remove('cursor')}', kind: kind, data: said),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What [ask] reads from the sample of its reply, once it is seen to have
/// asked as the sample of its arguments does.
Future<T> asks<T>(
  String sample,
  Future<T> Function(CalendarClient calendars) ask,
) async {
  final [method, ...rest] = sample.split('/');
  final tail = rest.isEmpty ? '' : '.${rest.single}';
  final home = Golden('$method.reply$tail');
  final said = await ask(CalendarClient(home));
  final args = golden('$method.args$tail')! as Map<Object?, Object?>;
  expect(home.method, 'calendar.$method');
  // Null is as good as left out.
  Map<Object?, Object?> given(Map<Object?, Object?> args) => {
    for (final MapEntry(:key, :value) in args.entries) key: ?value,
  };
  expect(args.keys, containsAll(home.args.keys));
  expect(given(home.args), given(args));
  return said;
}

When timed(String day, String start, String end) =>
    Timed(Wall.parse('${day}T$start:00'), Wall.parse('${day}T$end:00'), zone);

const tuesdays = Repeat(Every.week, weekdays: [DateTime.tuesday]);
const guests = ['bo', 'helper'];

final hike = What(
  when: timed('2026-01-06', '08:00', '12:00'),
  title: '爬山',
  place: '西山',
  notes: '帶水',
  remind: const [1440, 30],
);
final later = What(
  when: timed('2026-01-13', '10:00', '14:00'),
  title: '爬山，晚一點',
);
final north = What(when: timed('2026-01-20', '08:00', '12:00'), title: '爬北山');
final away = What(
  when: Whole(Day(2026, 1, 9), Day(2026, 1, 10)),
  title: '出門',
  free: true,
);

/// An event as one saw it who changes it now.
EventView seen(String id, String version) => EventView(
  calendar: own,
  id: id,
  version: version,
  event: Plan(hike),
  organiser: 'ana',
);

void main() {
  test('calendars are listed, made, named, shared and deleted', () async {
    final [mine, lessons] = await asks('list', (c) => c.list());
    expect((mine.id, mine.name, mine.isOwn), (own, null, true));
    expect((lessons.id, lessons.name, lessons.isOwn), (made, '課外班', false));
    expect((lessons.level, lessons.sharing), (Level.manage, null));
    final other = await asks('list/of', (c) => c.list(of: ['ana']));
    expect(other.single.level, Level.busy);

    final looked = await asks('look', (c) => c.look(made));
    expect(looked.sharing!.dots, {'bo': Level.write});
    expect(looked.sharing!.everyone, isNull);
    final begun = await asks('make', (c) => c.make('孩子的課', id: 'c1'));
    expect((begun.id, begun.name), (made, '孩子的課'));
    expect(begun.sharing!.dots, isEmpty);
    final named = await asks('name', (c) => c.name(made, '課外班', id: 'c2'));
    expect(named.name, '課外班');

    final one = await asks(
      'share',
      (c) => c.share(made, id: 'c3', dot: 'bo', level: Level.write),
    );
    expect(one.sharing!.dots, {'bo': Level.write});
    final all = await asks(
      'share/everyone',
      (c) => c.share(made, id: 'c4', level: Level.read),
    );
    expect(all.sharing!.everyone, Level.read);
    final off = await asks('share/off', (c) => c.share(made, id: 'c5'));
    expect(off.sharing!.everyone, isNull);
    await asks('delete', (c) => c.delete(made, id: 'c6'));
  });

  test('what is on them is read, and when people are busy', () async {
    final hidden = await asks(
      'between/busy',
      (c) => c.between(monday, sunday, zone: zone, calendars: [own]),
    );
    expect([for (final t in hidden) t.brief], [null, null]);
    expect(hidden.first.start.millisecondsSinceEpoch, 1767657600000);

    final [first, doctor, days] = await CalendarClient(
      Golden('between.reply'),
    ).between(monday, sunday, zone: zone, calendars: [own]);
    final brief = first.brief!;
    expect((brief.event, brief.date), ('e1', Day(2026, 1, 6)));
    expect((brief.title, brief.place), ('爬山', '西山'));
    expect(brief.when, hike.when);
    expect(brief.remind, [1440, 30]);
    expect((brief.repeats, brief.guests, brief.change), (true, 2, true));
    expect((brief.invited, brief.answer), (false, null));
    expect((doctor.brief!.private, doctor.days), (true, null));
    expect(days.spans, (Day(2026, 1, 9), Day(2026, 1, 10)));
    expect(days.brief!.free, isTrue);

    final busy = await asks(
      'busy',
      (c) => c.busy(['ana', 'bo', 'nobody'], monday, sunday, zone: zone),
    );
    expect(
      {for (final MapEntry(:key, :value) in busy.entries) key: value?.length},
      {'ana': 2, 'bo': 1, 'nobody': null},
    );
    expect(busy['bo']!.single.sure, isTrue);
  });

  test('an event is added and looked at', () async {
    final added = await asks(
      'add',
      (c) => c.add(
        own,
        Plan(hike, repeat: tuesdays, guests: guests),
        id: 'e1',
      ),
    );
    expect((added.id, added.version, added.organiser), ('e1', 'e1', 'ana'));
    expect(added.what, hike);
    expect(added.event.repeat!.written, tuesdays.written);
    expect(added.guests, {'bo': null, 'helper': null});
    final plain = await asks(
      'add/days',
      (c) => c.add(own, Plan(away), id: 'e2'),
    );
    expect((plain.what, plain.repeats), (away, false));

    final whole = await asks('get', (c) => c.get(own, 'e1'));
    expect(whole.apart, [Day(2026, 1, 13)]);
    expect(whole.guests, {'bo': Reply.yes, 'helper': null});
    final once = await asks(
      'get/one',
      (c) => c.get(own, 'e1', on: Day(2026, 1, 13)),
    );
    expect((once.on, once.what), (Day(2026, 1, 13), later));
    expect((once.event.what, once.change), (hike, false));
  });

  test(
    'one time, those from one on, or all are changed and called off',
    () async {
      final one = await asks(
        'change/one',
        (c) => c.change(
          seen('e1', 'e1'),
          Plan(later),
          id: 'h1',
          scope: Scope.one,
          on: Day(2026, 1, 13),
        ),
      );
      expect(one!.apart, [Day(2026, 1, 13)]);
      final from = await asks(
        'change/from',
        (c) => c.change(
          seen('e1', 'h1'),
          Plan(north, repeat: tuesdays, guests: guests),
          id: 'h2',
          scope: Scope.from,
          on: Day(2026, 1, 20),
        ),
      );
      expect((from!.id, from.what), ('h2', north));
      final all = await asks(
        'change',
        (c) => c.change(
          seen('e1', 'h2'),
          Plan(What(when: hike.when, title: '爬山，只這一次')),
          id: 'h3',
        ),
      );
      expect((all!.version, all.repeats), ('h3', false));

      final without = await asks(
        'cancel/one',
        (c) => c.cancel(
          seen('h2', 'h2'),
          id: 'x1',
          scope: Scope.one,
          on: Day(2026, 1, 27),
        ),
      );
      expect(without!.apart, [Day(2026, 1, 27)]);
      final shorter = await asks(
        'cancel/from',
        (c) => c.cancel(
          seen('h2', 'x1'),
          id: 'x2',
          scope: Scope.from,
          on: Day(2026, 2, 10),
        ),
      );
      expect(shorter!.event.repeat!.last, Day(2026, 2, 9));
      expect(
        await asks('cancel', (c) => c.cancel(seen('e1', 'h3'), id: 'x3')),
        isNull,
      );
    },
  );

  test('who is invited answers, to all or to one', () async {
    final all = await asks(
      'answer',
      (c) => c.answer(seen('e1', 'e1'), Reply.yes, id: 'a-bo'),
    );
    expect(all!.guests, {'bo': Reply.yes, 'helper': null});
    await asks(
      'answer/one',
      (c) => c.answer(
        seen('e1', 'e1'),
        Reply.no,
        id: 'a-helper',
        on: Day(2026, 1, 13),
      ),
    );
  });

  test('what changes is told, and what is not known passed over', () async {
    final news = await CalendarClient(
      Golden('follow.event.changed'),
    ).follow().single;
    expect((news as Changed).calendars, {'own_bo'});
    expect(news.list, isFalse);
    expect(
      await CalendarClient(Golden('later.follow.event')).follow().toList(),
      isEmpty,
    );
  });

  test('what a person can be refused has its words', () {
    // `not_found: what is said to people`.
    String code(Object? fault) => (fault! as String).split(':').first;
    for (final words in [CalendarStrings.en, CalendarStrings.zh]) {
      String why(Object? fault) => words.why(BackendError(code(fault)));
      final none = why(golden('later.fault'));
      // These are the page's own doing, or the home's, and not the person's.
      expect(
        {
          for (final fault in golden('faults')! as List<Object?>)
            if (why(fault) == none) code(fault),
        },
        {'bad_id', 'conflict', 'bad_request', 'resume_expired', 'storage'},
      );
    }
  });

  // The last: it looks back at the others.
  test('no sample is left out', () {
    final all = {
      for (final file in Directory('test/golden').listSync())
        if (file.uri.pathSegments.last case final name
            when name.endsWith('.cbor'))
          name.substring(0, name.length - '.cbor'.length),
    };
    expect(all.difference(read), isEmpty);
  });
}

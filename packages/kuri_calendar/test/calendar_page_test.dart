import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_calendar/kuri_calendar.dart';
import 'package:kuri_calendar/src/api.dart';
import 'package:kuri_calendar/src/calendar_page.dart';
import 'package:kuri_calendar/src/calendars.dart';
import 'package:kuri_calendar/src/coming.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/strings.dart';
import 'package:kuri_calendar/src/when.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../example/main.dart';
import 'fake_calendar.dart';

final day = Day(2026, 12, 24);
const wide = Size(1280, 900);
const phone = Size(390, 780);
const en = CalendarStrings.en;

void main() {
  late FakeCalendars all;
  late FakeHost host;
  late FakeCalendarBackend ana;
  late Calendars calendars;
  late Coming coming;

  setUp(() {
    all = FakeCalendars(['ana', 'bo', 'cy']);
    host = FakeHost();
    ana = all.at('ana');
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = wide,
    String place = '',
    Locale locale = const Locale('en'),
    Rooms? rooms,
    FindTime? findTime,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    host.place.value = place;
    final shell = Shell(who: FakeHousehold('ana'), backend: ana, host: host);
    calendars = Calendars(shell, now: () => DateTime(2026, 12, 24, 10, 10));
    coming = Coming(calendars, telling: tellingOf(en, calendars));
    calendars.start();
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: wabLight,
        home: Scaffold(
          body: CalendarPage(
            calendars: calendars,
            coming: coming,
            who: shell.who,
            rooms: rooms,
            findTime: findTime,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A test of the page, which is stopped at its end.
  void testPage(String what, WidgetTesterCallback test) =>
      testWidgets(what, (tester) async {
        await test(tester);
        await tester.pumpWidget(const SizedBox());
        coming.stop();
        calendars.stop();
      });

  /// Something that is on, by what it is called to those who do not see it.
  Finder on(String title) => find.bySemanticsLabel(RegExp('^$title,'));

  Future<void> press(WidgetTester tester, Finder what) async {
    // What was written just before may have to be drawn first.
    await tester.pump();
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Map<Object?, Object?> sent(String method) => ana.last('calendar.$method');

  testPage('a week, and from it a month, a list and a day', (tester) async {
    all
      ..on('ana', day, 11, 'Dentist')
      ..on('ana', day.plus(20), 11, 'Next year');
    await open(tester);
    expect(find.text('December 2026'), findsNWidgets(2));
    expect(on('Dentist'), findsOneWidget);
    await press(tester, find.text(en.byMonth));
    expect(host.place.value, 'month/2026-12-24');
    expect(host.store['shape'], 'month');
    expect(find.text('11:00 Dentist'), findsOneWidget);
    await press(tester, find.text(en.byList));
    expect(on('Dentist'), findsOneWidget);
    expect(on('Next year'), findsOneWidget);
    await press(tester, find.text('Today  Thu 24 Dec'));
    expect(host.place.value, 'day/2026-12-24');
  });

  testPage('one is opened, and back leads to the days', (tester) async {
    all.on('bo', day, 11, 'Tiles', guests: ['ana', 'cy']);
    await open(tester, place: 'week/2026-12-24');
    await press(tester, on('Tiles'));
    expect(host.place.value, 'e/own_bo/e1/2026-12-24');
    expect(find.text('Bo'), findsOneWidget);
    expect(find.text('2 guests'), findsOneWidget);
    expect(find.byTooltip(en.edit), findsNothing, reason: 'it is Bo’s');
    await press(tester, find.text('Maybe'));
    expect(sent('answer')['answer'], 'maybe');
    expect(sent('answer').containsKey('on'), isFalse);
    expect(find.textContaining('1 maybe'), findsOneWidget);
    await press(tester, find.byTooltip(en.close));
    expect(host.place.value, 'week/2026-12-24');
  });

  testPage('an address of an event shows its days behind it', (tester) async {
    all.on('ana', Day(2027, 3, 9), 11, 'Spring');
    await open(tester, place: 'e/own_ana/e1');
    expect(find.text('March 2027'), findsNWidgets(2));
    await press(tester, find.byTooltip(en.close));
    expect(host.place.value, 'week/2027-03-09');
  });

  testPage('one that is gone', (tester) async {
    await open(tester, place: 'e/own_ana/e9');
    expect(find.text(en.gone), findsOneWidget);
  });

  testPage('a new one, with the next half hour offered', (tester) async {
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await tester.enterText(find.widgetWithText(TextField, en.title), 'Tea');
    await press(tester, find.text(en.save));
    expect(sent('add')['calendar'], 'own_ana');
    expect(sent('add')['event'], {
      'what': {
        'title': 'Tea',
        'when': {
          'type': 'timed',
          'start': '2026-12-24T10:30:00',
          'end': '2026-12-24T11:00:00',
          'zone': here,
        },
        'remind': [15],
      },
    });
    expect(on('Tea'), findsOneWidget);
    expect(calendars.writing, isFalse);
  });

  testPage('sent again after no answer, it is made once', (tester) async {
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await tester.enterText(find.widgetWithText(TextField, en.title), 'Tea');
    ana.fails['calendar.add'] = const BackendError(
      'unavailable',
      offline: true,
    );
    await press(tester, find.text(en.save));
    expect(find.textContaining('cannot be reached'), findsOneWidget);
    final first = sent('add')['id'];
    ana.fails.clear();
    await press(tester, find.text(en.save));
    expect(sent('add')['id'], first);
  });

  testPage('what is written is not lost by leaving', (tester) async {
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await press(tester, find.byTooltip(en.close));
    expect(find.text(en.loseIt), findsNothing, reason: 'nothing was written');
    await press(tester, find.text(en.newEvent));
    await tester.enterText(find.widgetWithText(TextField, en.title), 'Tea');
    expect(calendars.writing, isTrue);
    await press(tester, find.byTooltip(en.close));
    await press(tester, find.text(en.stay));
    expect(find.text('Tea'), findsOneWidget);
    await press(tester, find.byTooltip(en.close));
    await press(tester, find.text(en.leave));
    expect(calendars.writing, isFalse);
    expect(ana.count('calendar.add'), 0);
  });

  testPage('the end goes along with the beginning', (tester) async {
    await open(tester);
    await press(tester, find.text(en.newEvent));
    Finder time(String text) => find.widgetWithText(TextField, text);
    await tester.enterText(time('10:30'), '14:00');
    await tester.pumpAndSettle();
    expect(time('14:30'), findsOneWidget);
    await tester.enterText(time('14:30'), '13');
    await tester.pumpAndSettle();
    expect(find.text(en.endsBefore), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, en.save))
          .onPressed,
      isNull,
    );
    await tester.enterText(time('13'), '1');
    await tester.pumpAndSettle();
    expect(find.text(en.endsBefore), findsOneWidget);
    await tester.enterText(time('1'), '16:15');
    await press(tester, find.text(en.save));
    final when = ((sent('add')['event']! as Map)['what'] as Map)['when'] as Map;
    expect(
      (when['start'], when['end']),
      ('2026-12-24T14:00:00', '2026-12-24T16:15:00'),
    );
  });

  testPage('an end after midnight, digit by digit, and back', (tester) async {
    await open(tester);
    await press(tester, find.text(en.newEvent));
    Finder time(String text) => find.widgetWithText(TextField, text);
    await tester.enterText(time('10:30'), '20:00');
    await tester.pumpAndSettle();
    var was = '20:30';
    for (final typed in ['2', '21', '21:3', '21:30']) {
      await tester.enterText(time(was), was = typed);
      await tester.pumpAndSettle();
    }
    String end() {
      final add = sent('add')['event']! as Map;
      return (((add['what'] as Map)['when'] as Map)['end']) as String;
    }

    await press(tester, find.text(en.save));
    expect(end(), '2026-12-24T21:30:00');
    await press(tester, find.text(en.newEvent));
    await tester.enterText(time('10:30'), '20:00');
    await tester.pumpAndSettle();
    await tester.enterText(time('20:30'), '1:00');
    await press(tester, find.text(en.save));
    expect(end(), '2026-12-25T01:00:00');
  });

  testPage('no time is written, and then none is needed', (tester) async {
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await tester.enterText(find.widgetWithText(TextField, '10:30'), 'x');
    await tester.pumpAndSettle();
    expect(find.text(en.noTime), findsOneWidget);
    await press(tester, find.byType(Checkbox));
    await press(tester, find.byType(Checkbox));
    expect(find.text(en.noTime), findsNothing);
    expect(find.widgetWithText(TextField, '10:30'), findsOneWidget);
  });

  testPage('those invited, and whether they are busy then', (tester) async {
    all.on('bo', day, 10, 'Secret', minutes: 90);
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await press(tester, find.text(en.invite));
    await press(tester, find.text('Bo'));
    await press(tester, find.text('Cy'));
    await press(tester, find.text(en.add));
    expect(find.text(en.isBusy), findsOneWidget);
    expect(find.text(en.isFree), findsNWidgets(2), reason: 'Ana too');
    await press(tester, find.text(en.findFree));
    expect(find.widgetWithText(TextField, '11:30'), findsOneWidget);
    expect(find.text(en.isBusy), findsNothing);
    await press(tester, find.text(en.save));
    expect((sent('add')['event']! as Map)['guests'], ['bo', 'cy']);
  });

  testPage('one time of those that repeat is changed alone', (tester) async {
    all.on(
      'ana',
      Day(2026, 12, 22),
      11,
      'Stand-up',
      repeat: const Repeat(Every.day),
    );
    await open(tester, place: 'e/own_ana/e1/2026-12-24');
    expect(find.text('Every day'), findsOneWidget);
    await press(tester, find.byTooltip(en.edit));
    await tester.enterText(find.widgetWithText(TextField, en.place), 'Roof');
    await press(tester, find.text(en.save));
    await press(tester, find.text(en.scope(Scope.one)));
    final to = sent('change')['to']! as Map;
    expect((to['type'], to['on']), ('one', '2026-12-24'));
    expect((to['now'] as Map)['place'], 'Roof');
    expect(find.text(en.apartNote), findsOneWidget);
    expect(host.place.value, 'e/own_ana/e1/2026-12-24');
  });

  testPage('put on the clocks here, others are busy at that time', (
    tester,
  ) async {
    all
      ..add(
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
          guests: ['bo'],
        ),
      )
      ..on('bo', day, 20, 'Secret');
    await open(tester, place: 'e/own_ana/e1');
    await press(tester, find.byTooltip(en.edit));
    await press(tester, find.byTooltip(en.zone));
    await press(tester, find.text('$here (${en.zoneHere})'));
    expect(find.text(en.isBusy), findsOneWidget);
  });

  testPage('one time alone is put on another day', (tester) async {
    all.on(
      'ana',
      Day(2026, 12, 22),
      11,
      'Stand-up',
      repeat: const Repeat(Every.week, weekdays: [2, 4]),
    );
    await open(tester, place: 'e/own_ana/e1/2026-12-24');
    await press(tester, find.byTooltip(en.edit));
    Future<void> to(int date) async {
      await press(tester, find.byType(OutlinedButton).first);
      await press(tester, find.text('$date').last);
    }

    await to(29);
    await to(25);
    await press(tester, find.text(en.save));
    await press(tester, find.text(en.scope(Scope.one)));
    final change = sent('change')['to']! as Map;
    expect((change['type'], change['on']), ('one', '2026-12-24'));
    expect(
      ((change['now'] as Map)['when'] as Map)['start'],
      '2026-12-25T11:00:00',
    );
  });

  testPage('one that is made to repeat on another day', (tester) async {
    all.on('ana', day, 11, 'Tea');
    await open(tester, place: 'e/own_ana/e1');
    final tea = tester.getRect(on('Tea'));
    expect(
      tester.getSemantics(on('Tea').first),
      isSemantics(isSelected: true),
      reason: 'the address names no date',
    );
    final mouse = await tester.startGesture(
      tea.center,
      kind: PointerDeviceKind.mouse,
    );
    for (var n = 0; n < 4; n++) {
      await mouse.moveBy(const Offset(0, 12));
      await tester.pump();
    }
    await mouse.up();
    await tester.pumpAndSettle();
    expect(host.place.value, 'e/own_ana/e1');
    await press(tester, find.byTooltip(en.edit));
    await press(tester, find.byTooltip(en.repeats));
    await press(
      tester,
      find.text(en.repeat(const Repeat(Every.day), day, day)),
    );
    await press(tester, find.text(en.save));
    expect(host.place.value, 'e/own_ana/e1/2026-12-24');
    expect(find.text(en.gone), findsNothing);
  });

  testPage('the open one is drawn elsewhere, and stays open', (tester) async {
    all.on(
      'ana',
      Day(2026, 12, 22),
      11,
      'Tea',
      repeat: const Repeat(Every.week, weekdays: [2]),
    );
    await open(tester, place: 'e/own_ana/e1/2026-12-22');
    final tea = tester.getRect(on('Tea'));
    final mouse = await tester.startGesture(
      tea.center,
      kind: PointerDeviceKind.mouse,
    );
    for (var n = 0; n < 4; n++) {
      await mouse.moveBy(Offset(tea.width / 4, 0));
      await tester.pump();
    }
    await mouse.up();
    await tester.pumpAndSettle();
    await press(tester, find.text(en.scope(Scope.all)));
    expect(host.place.value, 'e/own_ana/e1/2026-12-23');
    expect(find.text(en.gone), findsNothing);
  });

  testPage('two are busy at the same time', (tester) async {
    all
      ..on('bo', day, 11, 'Secret')
      ..on('bo', day, 11, 'Another');
    await open(tester);
    calendars.lookAt('bo', true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testPage('a day of the month says how many it does not show', (tester) async {
    // Long ones, and one day in the middle that has more than there is room.
    for (var n = 0; n < 3; n++) {
      all.add(
        'ana',
        Plan(What(when: Whole(day.plus(-3), day.plus(2)), title: 'Long $n')),
      );
    }
    for (var n = 0; n < 3; n++) {
      all.on('ana', day, 9 + n, 'Short $n');
    }
    await open(tester, place: 'month/2026-12-24', size: const Size(1280, 640));
    final shown = [
      for (var n = 0; n < 3; n++) find.text('Long $n').evaluate().length,
    ];
    final hidden = shown.where((n) => n == 0).length;
    expect(hidden, greaterThan(0), reason: 'there is no room for all');
    // Each of the six days says so.
    expect(
      find.textContaining(RegExp(r'^\+?\d+ more$|^\+\d+')),
      findsNWidgets(6),
    );
  });

  testPage('what cannot be read is asked for in its time', (tester) async {
    all.on('ana', day, 11, 'Dentist');
    await open(tester);
    int asked() => ana.count('calendar.between');
    for (final (code, least) in [('unavailable', 2), ('denied', 0)]) {
      ana.fails['calendar.between'] = BackendError(code);
      all.tell(list: false);
      await tester.pump();
      await tester.pump();
      final before = asked();
      for (var n = 0; n < 30; n++) {
        calendars.paint('own_ana', n);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(asked() - before, inInclusiveRange(least, 4), reason: code);
      ana.fails.clear();
      all.tell(list: false);
      await tester.pumpAndSettle();
      expect(on('Dentist'), findsOneWidget);
    }
  });

  testPage('one that was read stays, though it is not read again', (
    tester,
  ) async {
    all.on('ana', day, 11, 'Dentist');
    await open(tester, place: 'e/own_ana/e1');
    ana.fails['calendar.get'] = BackendError('timeout');
    all.tell(list: false);
    await tester.pumpAndSettle();
    expect(find.byTooltip(en.edit), findsOneWidget);
    ana.fails.clear();
    await press(tester, find.text(en.tryAgain));
    expect(find.text(en.tryAgain), findsNothing);
  });

  testPage('answered for one time alone, that one is shown', (tester) async {
    all.on(
      'bo',
      day,
      11,
      'Tea',
      guests: ['ana'],
      repeat: const Repeat(Every.day),
    );
    await open(tester, place: 'e/own_bo/e1');
    await press(tester, find.text(en.reply(Reply.yes)));
    await press(tester, find.text(en.scope(Scope.one)));
    expect(sent('answer')['on'], '2026-12-24');
    expect(
      find.widgetWithText(FilledButton, en.reply(Reply.yes)),
      findsOneWidget,
    );
  });

  testPage('one that takes no time says that, and not that it is private', (
    tester,
  ) async {
    all.add(
      'ana',
      Plan(What(when: Whole(day, day), title: 'Holiday', free: true)),
    );
    await open(tester, place: 'e/own_ana/e1');
    expect(find.byTooltip(en.isFree), findsOneWidget);
    expect(find.byTooltip(en.private), findsNothing);
  });

  testPage('the calendar it was to be on is gone', (tester) async {
    final family = all.make('ana', 'Family');
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await press(tester, find.byType(DropdownButton<String>));
    await press(tester, find.text('Family').last);
    all.make('ana', 'Choir');
    all.calendars.remove(family);
    all.tell();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, en.save))
          .onPressed,
      isNull,
    );
  });

  testPage('and only one’s own is left', (tester) async {
    final family = all.make('ana', 'Family');
    await open(tester);
    await press(tester, find.text(en.newEvent));
    await press(tester, find.byType(DropdownButton<String>));
    await press(tester, find.text('Family').last);
    await tester.enterText(find.widgetWithText(TextField, en.title), 'Tea');
    all.calendars.remove(family);
    all.tell();
    await tester.pumpAndSettle();
    await press(tester, find.byType(DropdownButton<String>));
    await press(tester, find.text('Ana').last);
    await press(tester, find.text(en.save));
    expect(sent('add')['calendar'], 'own_ana');
  });

  testPage('who comes is not changed for one time alone', (tester) async {
    all.on(
      'ana',
      Day(2026, 12, 22),
      11,
      'Stand-up',
      repeat: const Repeat(Every.day),
      guests: ['bo'],
    );
    await open(tester, place: 'e/own_ana/e1/2026-12-24');
    await press(tester, find.byTooltip(en.edit));
    await press(tester, find.byTooltip(en.uninvite('Bo')));
    await press(tester, find.text(en.save));
    expect(find.text(en.scope(Scope.one)), findsNothing);
    await press(tester, find.text(en.scope(Scope.from)));
    final to = sent('change')['to']! as Map;
    expect((to['now'] as Map).containsKey('guests'), isFalse);
    // The later ones are another event, which is the one shown now.
    expect(host.place.value, 'e/own_ana/${sent('change')['id']}/2026-12-24');
    expect(find.text('Stand-up'), findsWidgets);
  });

  testPage('changed by someone meanwhile, theirs stays too', (tester) async {
    final event = all.on('ana', day, 11, 'Tea');
    await open(tester, place: 'e/own_ana/e1/2026-12-24');
    await press(tester, find.byTooltip(en.edit));
    await tester.enterText(find.widgetWithText(TextField, en.place), 'Roof');
    event
      ..plan = Plan(event.plan.what.copy(title: 'Coffee'))
      ..version = 2;
    await press(tester, find.text(en.save));
    expect(find.text(en.changedSince), findsOneWidget);
    await press(tester, find.text(en.save));
    expect((event.plan.what.title, event.plan.what.place), ('Coffee', 'Roof'));
  });

  testPage('called off, of those that repeat this and the later', (
    tester,
  ) async {
    final event = all.on(
      'ana',
      Day(2026, 12, 22),
      11,
      'Stand-up',
      repeat: const Repeat(Every.day),
    );
    await open(tester, place: 'e/own_ana/e1/2026-12-24');
    await press(tester, find.byTooltip(en.delete));
    await press(tester, find.text(en.scope(Scope.from)));
    expect('${event.plan.repeat!.last}', '2026-12-23');
    expect(find.byTooltip(en.delete), findsNothing);
    expect(on('Stand-up'), findsNWidgets(2));
  });

  testPage('drawn with the mouse: a new one, moved, and longer', (
    tester,
  ) async {
    final event = all.on('ana', day, 11, 'Tea');
    await open(tester);
    Future<void> draw(Offset from, Offset by) async {
      final mouse = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      for (var n = 0; n < 4; n++) {
        await mouse.moveBy(by / 4);
        await tester.pump();
      }
      await mouse.up();
      await tester.pumpAndSettle();
    }

    final tea = tester.getRect(on('Tea'));
    await draw(tea.center, Offset(tea.width, 48));
    expect('${(event.plan.what.when as Timed).start}', '2026-12-25T12:00:00');
    final moved = tester.getRect(on('Tea'));
    await draw(moved.bottomCenter - const Offset(0, 3), const Offset(0, 24));
    expect('${(event.plan.what.when as Timed).end}', '2026-12-25T13:30:00');
    await draw(tea.topCenter + const Offset(0, 1), const Offset(0, 40));
    expect(find.widgetWithText(TextField, '11:00'), findsOneWidget);
    expect(find.widgetWithText(TextField, '12:00'), findsOneWidget);
  });

  testPage('a finger does not move what it scrolls over', (tester) async {
    final event = all.on('ana', day, 11, 'Tea');
    await open(tester);
    await tester.drag(on('Tea'), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect('${(event.plan.what.when as Timed).start}', '2026-12-24T11:00:00');
    expect(ana.count('calendar.change'), 0);
  });

  testPage('set elsewhere, it is said when it is there and here', (
    tester,
  ) async {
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
    await open(tester, place: 'e/own_ana/e1/2026-12-24');
    expect(find.text('Fri 25 Dec  09:00 – 10:00'), findsOneWidget);
    expect(
      find.text('Thu 24 Dec  20:00 – 21:00 in America/New_York'),
      findsOneWidget,
    );
  });

  testPage('a calendar is made, shared and done away with', (tester) async {
    await open(tester);
    await press(tester, find.byTooltip(en.newCalendar));
    await tester.enterText(find.byType(TextField), 'Family');
    await press(tester, find.text(en.add));
    final family = all.calendars.values.last;
    expect(family.name, 'Family');
    await press(tester, find.byTooltip(en.optionsOf('Family')));
    await press(tester, find.text(en.share));
    await press(tester, find.text(en.addSomeone));
    await press(tester, find.text('Bo'));
    await press(tester, find.text(en.add));
    expect(family.shared, {'bo': Level.read});
    await press(tester, find.text(en.level(Level.read)));
    await press(tester, find.text(en.level(Level.write)).last);
    expect(family.shared, {'bo': Level.write});
    await press(tester, find.text(en.close));
    await press(tester, find.byTooltip(en.optionsOf('Family')));
    await press(tester, find.text(en.deleteCalendar));
    await press(tester, find.widgetWithText(FilledButton, en.deleteCalendar));
    expect(all.calendars.containsKey(family.id), isFalse);
    expect(find.text('Family'), findsNothing);
  });

  testPage('one’s own cannot be renamed or deleted', (tester) async {
    await open(tester);
    await press(tester, find.byTooltip(en.optionsOf('Ana')));
    expect(find.text(en.share), findsOneWidget);
    expect(find.text(en.rename), findsNothing);
    expect(find.text(en.deleteCalendar), findsNothing);
  });

  testPage('what waits for an answer stands beside the days', (tester) async {
    all.on('bo', day.plus(30), 11, 'Tiles', guests: ['ana']);
    await open(tester);
    expect(find.text('${en.unanswered}  1'), findsOneWidget);
    await press(tester, find.text('Tiles'));
    await press(tester, find.text('Yes'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.textContaining(en.unanswered), findsNothing);
  });

  testPage('no way to the calendars, and then there is', (tester) async {
    const away = BackendError('unavailable', offline: true);
    ana.fails['calendar.list'] = away;
    await open(tester);
    expect(find.textContaining('cannot be reached'), findsOneWidget);
    ana.fails.clear();
    await press(tester, find.text(en.tryAgain));
    expect(find.text(en.tryAgain), findsNothing);
    expect(find.text('Thu'), findsOneWidget);
  });

  testPage('on a phone, in Chinese, with large letters', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const zh = CalendarStrings.zh;
    all
      ..on('ana', day, 11, '站会', guests: ['bo'], remind: [15])
      ..on('bo', day.plus(1), 11, '选瓷砖', guests: ['ana']);
    await open(tester, size: phone, locale: const Locale('zh'));
    expect(on('站会'), findsOneWidget);
    for (final shape in [zh.byDays, zh.byMonth, zh.byDay]) {
      await press(tester, find.byTooltip(zh.viewAs));
      await press(tester, find.widgetWithText(PopupMenuItem<Shape>, shape));
    }
    await press(tester, on('站会'));
    expect(find.text('Bo'), findsOneWidget);
    await press(tester, find.byTooltip(zh.edit));
    await press(tester, find.byTooltip(zh.close).last);
    await press(tester, find.byTooltip(zh.close));
    await press(tester, find.byTooltip(zh.calendars));
    expect(find.textContaining(zh.unanswered), findsOneWidget);
    await press(tester, find.text('选瓷砖'));
    expect(find.text(zh.willYou), findsOneWidget);
  });

  testWidgets('an event has with it what a shell puts there', (tester) async {
    tester.view
      ..physicalSize = wide
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    all.on('bo', day, 11, 'Tiles', guests: ['ana', 'room_1', 'cy']);
    final told = <Meant>[];
    final asked = <String>[];
    // Without anything of its own it is as it is by itself.
    expect(calendarWith().contracts, calendarApp.contracts);
    final app = calendarWith(
      contracts: const {'meet/1'},
      rooms: (_) => _Rooms(),
      withEvent: (shell) =>
          (context, meant) => TextButton(
            onPressed: () => told.add(meant),
            child: const Text('Meet'),
          ),
    );
    expect(app.contracts, {...calendarApp.contracts, 'meet/1'});
    host.place.value = 'e/own_bo/e1/2026-12-24';
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: wabLight,
        home: WhoIs(
          tell: (_, dot) => asked.add(dot),
          child: Alone(
            app,
            shell: Shell(who: FakeHousehold('ana'), backend: ana, host: host),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, find.text('Meet'));
    expect(told.single.people, ['bo', 'ana', 'cy']);
    expect((told.single.calendar, told.single.event), ('own_bo', 'e1'));
    // And who organises it and who is invited, where the shell knows.
    for (final someone in tester.widgetList<Someone>(find.byType(Someone))) {
      await press(tester, find.byWidget(someone));
    }
    expect(asked, ['bo', 'ana', 'ana', 'cy', 'cy']);
    await tester.pumpWidget(const SizedBox());
  });

  testPage('rooms are the shell’s to show, and no people', (tester) async {
    all
            .on('ana', day, 11, 'Tiles', guests: ['bo', 'room_1'])
            .answers['room_1'] =
        Reply.no;
    final rooms = _Rooms();
    await open(tester, place: 'e/own_ana/e1/2026-12-24', rooms: rooms);
    expect(find.text('1 guest'), findsOneWidget);
    expect(find.text('rooms {room_1: Reply.no} of e1'), findsOneWidget);
    await press(tester, find.byTooltip(en.delete));
    expect(find.text(en.deleteAsk(1)), findsOneWidget);
    await press(tester, find.text(en.keep));

    await press(tester, find.byTooltip(en.edit));
    expect(find.byType(InputChip), findsOneWidget, reason: 'Bo alone');
    expect(rooms.chosen, ['room_1']);
    expect(rooms.most, maxGuests - 1);
    expect(rooms.meeting!.event, (calendar: 'own_ana', event: 'e1'));
    expect(rooms.meeting!.when['start'], '2026-12-24T11:00:00');
    await tester.enterText(find.widgetWithText(TextField, '11:00'), '99:99');
    await tester.pump();
    expect(rooms.meeting, isNull, reason: 'that is no time');
    await tester.enterText(find.widgetWithText(TextField, '99:99'), '10:30');
    await press(tester, find.text('choose'));
    expect(rooms.meeting!.when['start'], '2026-12-24T10:30:00');
    await press(tester, find.text(en.save));
    final to = sent('change')['to']! as Map;
    expect((to['now'] as Map)['guests'], ['bo', 'room_1', 'room_2']);
    // And the shell says what they answer.
    expect(rooms.said, [(calendar: 'own_ana', event: 'e1', on: null)]);
  });

  testPage('a new one has a room, and is told of', (tester) async {
    final rooms = _Rooms();
    await open(tester, rooms: rooms);
    await press(tester, find.text(en.newEvent));
    expect(rooms.meeting!.event, isNull);
    await press(tester, find.text('choose'));
    await press(tester, find.text(en.save));
    expect((sent('add')['event']! as Map)['guests'], ['room_2']);
    expect(rooms.said, hasLength(1));
  });

  testPage('one that is drawn elsewhere asks its rooms again', (tester) async {
    all.on('ana', day, 11, 'Tiles', guests: ['room_1']).answers['room_1'] =
        Reply.yes;
    all.on('ana', day, 15, 'Tea');
    final rooms = _Rooms();
    await open(tester, rooms: rooms);
    for (final title in ['Tea', 'Tiles']) {
      final mouse = await tester.startGesture(
        tester.getCenter(on(title)),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(0, 30));
      await mouse.moveBy(const Offset(0, 30));
      await mouse.up();
      await tester.pumpAndSettle();
    }
    expect(rooms.said, [
      (calendar: 'own_ana', event: 'e1', on: null),
    ], reason: 'Tea has none');
  });

  const daily = Repeat(Every.day, count: 4);

  testPage('one time of it is moved, and its rooms are asked', (tester) async {
    all.on('ana', day, 11, 'Tiles', guests: ['room_1', 'bo'], repeat: daily);
    final rooms = _Rooms();
    await open(tester, place: 'e/own_ana/e1/2026-12-25', rooms: rooms);
    await press(tester, find.byTooltip(en.edit));
    // From this time on, of which there are three.
    expect(rooms.meeting!.when['start'], '2026-12-25T11:00:00');
    expect((rooms.meeting!.repeat!['until']! as Map)['times'], 3);
    // Another room and off again: that is nobody else who comes.
    await press(tester, find.text('choose'));
    await press(tester, find.text('drop'));
    await tester.enterText(find.widgetWithText(TextField, '11:00'), '10:00');
    await press(tester, find.text(en.save));
    await press(tester, find.text(en.scope(Scope.one)));
    expect(rooms.said, [(calendar: 'own_ana', event: 'e1', on: '2026-12-25')]);

    // Called otherwise, it has its rooms as before.
    await press(tester, find.byTooltip(en.edit));
    await tester.enterText(find.widgetWithText(TextField, 'Tiles'), 'Tea');
    await press(tester, find.text(en.save));
    await press(tester, find.text(en.scope(Scope.all)));
    expect(rooms.said, hasLength(1));
  });

  testPage('one that was put on another day repeats as it did', (tester) async {
    final tuesday = Day(2026, 12, 22);
    final e = all.on(
      'ana',
      tuesday,
      11,
      'Tiles',
      guests: ['room_1'],
      repeat: const Repeat(Every.week, weekdays: [2]),
    );
    e.once[tuesday.plus(7)] = e.plan.what.copy(
      when: e.plan.what.when.plusDays(8),
    );
    final rooms = _Rooms();
    await open(tester, place: 'e/own_ana/e1/2026-12-29', rooms: rooms);
    await press(tester, find.byTooltip(en.edit));
    final at = rooms.meeting!;
    final first = Day.parse((at.when['start']! as String).split('T').first);
    expect(Repeat.read(at.repeat!).dates(first).first, first);
  });

  testPage('rooms are no people elsewhere either', (tester) async {
    all.on('ana', day, 11, 'Tiles', guests: ['room_1']);
    await open(tester, place: 'e/own_ana/e1', rooms: _Rooms());
    await press(tester, find.byTooltip(en.delete));
    expect(find.text(en.deleteAsk(0)), findsOneWidget);
    await press(tester, find.text(en.keep));
    // Without another way to find a time, the page looks for the rooms too.
    await press(tester, find.byTooltip(en.edit));
    expect(find.text(en.findFree), findsNothing, reason: 'nobody is invited');
    await press(tester, find.text(en.invite));
    await press(tester, find.text('Bo'));
    await press(tester, find.text(en.add));
    expect(sent('busy')['dots'], ['ana', 'bo']);
    await press(tester, find.text(en.findFree));
    expect(sent('busy')['dots'], ['room_1', 'ana', 'bo']);
  });

  testPage('a time is found by the shell', (tester) async {
    all.on('ana', day, 11, 'Tiles', guests: ['bo', 'room_1']);
    final asked = <Object?>[];
    DateTime? found;
    await open(
      tester,
      place: 'e/own_ana/e1/2026-12-24',
      rooms: _Rooms(),
      findTime:
          (
            context, {
            required dots,
            required from,
            required minutes,
            required event,
          }) async {
            asked.add((dots.join(' '), from, minutes, event?.event));
            return found;
          },
    );
    await press(tester, find.byTooltip(en.edit));
    await press(tester, find.text(en.findFree));
    expect(asked, [('ana bo room_1', DateTime(2026, 12, 24, 11), 60, 'e1')]);
    expect(find.text('11:00'), findsWidgets, reason: 'none was chosen');
    // An instant, however it is told.
    found = DateTime(2026, 12, 25, 14).toUtc();
    await press(tester, find.text(en.findFree));
    await press(tester, find.text(en.save));
    final what = ((sent('change')['to']! as Map)['now'] as Map)['what'] as Map;
    expect((what['when'] as Map)['start'], '2026-12-25T14:00:00');
    expect((what['when'] as Map)['end'], '2026-12-25T15:00:00');
  });

  testWidgets('it runs as a program by itself', (tester) async {
    tester.view
      ..physicalSize = wide
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const CalendarAlone());
    await tester.pumpAndSettle();
    expect(find.text('Family'), findsWidgets);
    // And stops with it.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  test('a place is read back as it is written', () {
    final at = Place.read(placeOf('own_a/b', 'e 1', day)) as AtEvent;
    expect((at.calendar, at.event, at.on), ('own_a/b', 'e 1', day));
    for (final odd in ['', 'x', 'week/never', 'e/only', 'e/%/x']) {
      Place.read(odd);
    }
  });
}

/// Rooms by their look, and what the page had to say of them.
class _Rooms implements Rooms {
  Meeting? meeting;
  List<String> chosen = const [];
  int most = 0;
  final said = <AskedRooms>[];

  @override
  bool has(String dot) => dot.startsWith('room_');

  @override
  Widget choosing(
    BuildContext context, {
    required Meeting? meeting,
    required List<String> chosen,
    required int most,
    required ValueChanged<List<String>> onChosen,
  }) {
    this
      ..meeting = meeting
      ..chosen = chosen
      ..most = most;
    return Row(
      children: [
        TextButton(
          onPressed: () => onChosen([...chosen, 'room_2']),
          child: const Text('choose'),
        ),
        TextButton(
          onPressed: () => onChosen([...chosen]..remove('room_2')),
          child: const Text('drop'),
        ),
      ],
    );
  }

  @override
  Widget withEvent(BuildContext context, RoomsOf rooms) =>
      Text('rooms ${rooms.answers} of ${rooms.event}');

  @override
  void asked(BuildContext context, AskedRooms event) => said.add(event);
}

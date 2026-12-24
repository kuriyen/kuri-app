// The calendar as a program by itself: this package, the least shell there is,
// and a home that is made up. That it can be built holds the package to what
// kuri_shell gives it; it is also a quick way to look at the pages.
//
//   tools/build-alone.sh kuri_calendar

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuri_calendar/kuri_calendar.dart';
import 'package:kuri_calendar/src/api.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/when.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../test/fake_calendar.dart';

void main() => runApp(const CalendarAlone());

class CalendarAlone extends StatefulWidget {
  const CalendarAlone({super.key});

  @override
  State<CalendarAlone> createState() => _CalendarAloneState();
}

class _CalendarAloneState extends State<CalendarAlone> {
  final _shell = _home();

  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: const [Locale('en'), Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: wabLight,
    darkTheme: wabDark,
    home: Alone(calendarApp, shell: _shell),
  );
}

Shell _home() {
  final all = FakeCalendars(['ana', 'bo', 'cy']);
  final today = Day.of(DateTime.now()), monday = today.monday;
  final family = all.make('bo', 'Family');
  all.calendars[family]!.shared['ana'] = Level.write;
  all
    ..on(
      'ana',
      monday,
      9,
      'Stand-up',
      minutes: 30,
      repeat: const Repeat(Every.week, weekdays: [1, 2, 3, 4, 5]),
      guests: ['bo', 'cy'],
      remind: [10],
    )
    ..on('ana', today, 14, 'Dentist', private: true)
    ..on('bo', today, 14, 'Choose the tiles', guests: ['ana'], minutes: 90)
    ..on('bo', monday.plus(1), 19, 'Choir', calendar: family)
    ..add(
      'bo',
      Plan(
        What(
          when: Whole(monday.plus(2), monday.plus(5)),
          title: 'Grandmother is here',
          free: true,
        ),
      ),
      calendar: family,
    )
    ..add(
      'ana',
      Plan(
        What(
          when: Timed(
            Wall(today, 20 * 60),
            Wall(today, 21 * 60),
            'America/New_York',
          ),
          title: 'Call with New York',
          place: 'https://meet.example.org/abc',
          notes: 'Bring the list: https://example.org/list',
        ),
      ),
    );
  return Shell(
    who: FakeHousehold('ana'),
    backend: all.at('ana'),
    host: FakeHost(),
  );
}

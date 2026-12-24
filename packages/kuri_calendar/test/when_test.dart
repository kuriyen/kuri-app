import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/when.dart';

List<String> dates(Repeat r, String first, [int n = 5]) => [
  for (final day in r.dates(Day.parse(first)).take(n)) '$day',
];

void main() {
  test('days', () {
    expect(Day.tryParse('2026-02-30'), isNull);
    expect(Day.tryParse('2026-2-3'), isNull);
    expect('${Day(2026, 1, 32)}', '2026-02-01');
    expect('${Day(2026, 1, 31).plusMonths(1)}', '2026-02-28');
    expect('${Day(2026, 12, 24).monday}', '2026-12-21');
    expect(Day(2026, 12, 24).weekday, 4);
    expect(Day(2027, 1, 1).since(Day(2026, 12, 24)), 8);
  });

  test('what a clock shows goes over midnight both ways', () {
    final late = Wall.parse('2026-12-31T23:30:00');
    expect('${late.plus(60)}', '2027-01-01T00:30:00');
    expect('${late.plus(-24 * 60)}', '2026-12-30T23:30:00');
    expect(late.plus(60).since(late), 60);
  });

  test('a time as it is typed', () {
    expect(minuteOf('18:05'), 18 * 60 + 5);
    expect(minuteOf('9：30'), 9 * 60 + 30);
    expect(minuteOf('1830'), 18 * 60 + 30);
    expect(minuteOf('9'), 9 * 60);
    for (final bad in ['', '24:00', '9:60', 'nine', '9:5']) {
      expect(minuteOf(bad), isNull, reason: bad);
    }
  });

  test('every other week on two days', () {
    expect(
      dates(
        const Repeat(Every.week, interval: 2, weekdays: [2, 4]),
        '2026-12-24',
      ),
      ['2026-12-24', '2027-01-05', '2027-01-07', '2027-01-19', '2027-01-21'],
    );
  });

  test('a date that a month does not have is passed over', () {
    expect(dates(const Repeat(Every.month), '2026-12-31', 3), [
      '2026-12-31',
      '2027-01-31',
      '2027-03-31',
    ]);
    expect(dates(const Repeat(Every.year), '2028-02-29', 2), [
      '2028-02-29',
      '2032-02-29',
    ]);
  });

  test('the last day, the fourth and the last of a weekday', () {
    Repeat on(MonthOn on) => Repeat(Every.month, monthOn: on);
    expect(dates(on(MonthOn.lastDay), '2026-12-31', 3), [
      '2026-12-31',
      '2027-01-31',
      '2027-02-28',
    ]);
    expect(dates(on(MonthOn.weekday), '2026-12-24', 3), [
      '2026-12-24',
      '2027-01-28',
      '2027-02-25',
    ]);
    // The fifth Thursday, which few months have.
    expect(dates(on(MonthOn.weekday), '2026-12-31', 2), [
      '2026-12-31',
      '2027-04-29',
    ]);
    expect(dates(on(MonthOn.lastWeekday), '2026-12-31', 3), [
      '2026-12-31',
      '2027-01-28',
      '2027-02-25',
    ]);
  });

  test('so many times, or up to a date and on it', () {
    expect(dates(const Repeat(Every.day, count: 2), '2026-12-24'), [
      '2026-12-24',
      '2026-12-25',
    ]);
    expect(dates(Repeat(Every.day, last: Day(2026, 12, 25)), '2026-12-24'), [
      '2026-12-24',
      '2026-12-25',
    ]);
  });

  test('moved, its day of the week goes along', () {
    final to = const Repeat(
      Every.week,
      weekdays: [1, 4],
    ).moved(Day(2026, 12, 24), Day(2026, 12, 25));
    expect(to.weekdays, [1, 5]);
    expect(
      const Repeat(
        Every.month,
        monthOn: MonthOn.lastDay,
      ).moved(Day(2026, 12, 31), Day(2026, 12, 30)).monthOn,
      MonthOn.date,
    );
  });

  test('written and read, all ways to repeat are the same', () {
    for (final r in [
      const Repeat(Every.day),
      const Repeat(Every.week, interval: 2, weekdays: [1, 7]),
      const Repeat(Every.month, monthOn: MonthOn.lastWeekday, count: 7),
      Repeat(Every.year, last: Day(2030, 1, 2)),
    ]) {
      expect(Repeat.read(r.written), r);
    }
    expect(const Repeat(Every.day).written, {
      'every': {'type': 'day'},
    });
  });
}

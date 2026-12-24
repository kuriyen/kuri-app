// When things are and how they repeat, by the rules of kuri-dot's calendars
// (calendar/src/when.rs): a time is what the clocks show in the place it was
// set for, and whole days have no place.

import 'package:flutter/foundation.dart' show listEquals;

import 'day.dart';

sealed class When {
  const When();

  factory When.read(Map<Object?, Object?> said) => switch (said) {
    {
      'type': 'timed',
      'start': final String start,
      'end': final String end,
      'zone': final String zone,
    } =>
      Timed(Wall.parse(start), Wall.parse(end), zone),
    {'type': 'days', 'first': final String first, 'last': final String last} =>
      Whole(Day.parse(first), Day.parse(last)),
    _ => throw FormatException('no time', said),
  };

  /// The date it begins on, where it is.
  Day get first;

  /// The same, so many days on.
  When plusDays(int days);

  Map<String, Object?> get written;
}

final class Timed extends When {
  const Timed(this.start, this.end, this.zone);

  final Wall start;
  final Wall end;

  /// The place's time zone, by its IANA name.
  final String zone;

  int get minutes => end.since(start);

  @override
  Day get first => start.day;

  @override
  Timed plusDays(int days) => plus(days * minutesOfDay);

  Timed plus(int minutes) =>
      Timed(start.plus(minutes), end.plus(minutes), zone);

  @override
  Map<String, Object?> get written => {
    'type': 'timed',
    'start': '$start',
    'end': '$end',
    'zone': zone,
  };

  @override
  bool operator ==(Object other) =>
      other is Timed &&
      other.start == start &&
      other.end == end &&
      other.zone == zone;

  @override
  int get hashCode => Object.hash(start, end, zone);
}

/// Whole days, the last included.
final class Whole extends When {
  const Whole(this.first, this.last);

  @override
  final Day first;
  final Day last;

  @override
  Whole plusDays(int days) => Whole(first.plus(days), last.plus(days));

  @override
  Map<String, Object?> get written => {
    'type': 'days',
    'first': '$first',
    'last': '$last',
  };

  @override
  bool operator ==(Object other) =>
      other is Whole && other.first == first && other.last == last;

  @override
  int get hashCode => Object.hash(first, last);
}

enum Every { day, week, month, year }

/// Which day of a month. The first time's is that one.
enum MonthOn {
  /// The first time's day of the month.
  date('date'),
  lastDay('last_day'),

  /// The first time's day of the week, as many weeks into the month as it is.
  weekday('weekday'),

  /// The last of the first time's day of the week.
  lastWeekday('last_weekday');

  const MonthOn(this.code);
  final String code;

  /// Whether something that is first on [first] may repeat so.
  bool fits(Day first) => switch (this) {
    date || weekday => true,
    lastDay => first.day == first.monthLength,
    lastWeekday => first.day + 7 > first.monthLength,
  };
}

const _weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// The most times something may be said to repeat, and the most periods from
/// one time to the next.
const maxCount = 1000;
const maxInterval = 100;

final class Repeat {
  const Repeat(
    this.every, {
    this.interval = 1,
    this.weekdays = const [],
    this.monthOn = MonthOn.date,
    this.count,
    this.last,
  }) : assert(count == null || last == null);

  factory Repeat.read(Map<Object?, Object?> said) {
    final every = said['every'], until = said['until'];
    final bad = FormatException('no way to repeat', said);
    final (count, last) = switch (until) {
      null => (null, null),
      {'type': 'count', 'times': final int times} => (times, null),
      {'type': 'date', 'last': final String last} => (null, Day.parse(last)),
      _ => throw bad,
    };
    final interval = switch (said['interval']) {
      null => 1,
      final int n => n,
      _ => throw bad,
    };
    Repeat repeat(
      Every every, {
      List<int> weekdays = const [],
      MonthOn monthOn = MonthOn.date,
    }) => Repeat(
      every,
      interval: interval,
      weekdays: weekdays,
      monthOn: monthOn,
      count: count,
      last: last,
    );
    return switch (every) {
      {'type': 'day'} => repeat(Every.day),
      {'type': 'year'} => repeat(Every.year),
      {'type': 'week', 'on': final List<Object?> on} => repeat(
        Every.week,
        weekdays: [
          for (final day in on)
            switch (_weekdays.indexOf('$day')) {
              -1 => throw bad,
              final n => n + 1,
            },
        ]..sort(),
      ),
      {'type': 'month', 'on': final String on} => repeat(
        Every.month,
        monthOn: MonthOn.values.firstWhere(
          (m) => m.code == on,
          orElse: () => throw bad,
        ),
      ),
      _ => throw bad,
    };
  }

  final Every every;
  final int interval;

  /// With [Every.week]: 1 for Monday, in their order. The first time's day is
  /// one of them.
  final List<int> weekdays;

  /// With [Every.month].
  final MonthOn monthOn;

  /// So many times, the first included; or up to a date and on it; or, with
  /// neither, for ever.
  final int? count;
  final Day? last;

  Repeat ending({int? count, Day? last}) => Repeat(
    every,
    interval: interval,
    weekdays: weekdays,
    monthOn: monthOn,
    count: count,
    last: last,
  );

  /// The same for something that is first on [to] and was on [from]: its day
  /// of the week goes along, and a month's last day may be none any more.
  Repeat moved(Day from, Day to) => Repeat(
    every,
    interval: interval,
    weekdays: every != Every.week
        ? const []
        : ({
            for (final day in weekdays)
              if (day != from.weekday) day,
            to.weekday,
          }.toList()..sort()),
    monthOn: monthOn.fits(to)
        ? monthOn
        : monthOn == MonthOn.lastWeekday
        ? MonthOn.weekday
        : MonthOn.date,
    count: count,
    last: switch (last) {
      final last? when last < to => to,
      final last => last,
    },
  );

  /// The dates of something that is first on [first], and then for as long as
  /// it goes on, or until there are no dates.
  Iterable<Day> dates(Day first) sync* {
    var left = count ?? -1;
    for (var n = 0; ; n += interval) {
      if (first.year + (every == Every.year ? n : 0) > 9000) return;
      for (final day in _period(first, n)) {
        if (day < first) continue;
        if (left == 0 || (last != null && day > last!)) return;
        yield day;
        left--;
      }
      if (n > 400000) return;
    }
  }

  /// Those in the [n]th period after that of [first]: a date that a month does
  /// not have is passed over.
  Iterable<Day> _period(Day first, int n) sync* {
    switch (every) {
      case Every.day:
        yield first.plus(n);
      case Every.week:
        for (final day in weekdays) {
          yield first.monday.plus(n * 7 + day - 1);
        }
      case Every.month:
        final month = Day(first.year, first.month + n, 1);
        final weekday = (first.weekday - month.weekday) % 7;
        final day = switch (monthOn) {
          MonthOn.date => first.day,
          MonthOn.lastDay => month.monthLength,
          MonthOn.weekday => 1 + weekday + (first.day - 1) ~/ 7 * 7,
          MonthOn.lastWeekday =>
            1 + weekday + (month.monthLength - 1 - weekday) ~/ 7 * 7,
        };
        if (day <= month.monthLength) yield month.plus(day - 1);
      case Every.year:
        final day = Day(first.year + n, first.month, first.day);
        if (day.month == first.month) yield day;
    }
  }

  Map<String, Object?> get written => {
    'every': switch (every) {
      Every.day => {'type': 'day'},
      Every.week => {
        'type': 'week',
        'on': [for (final day in weekdays) _weekdays[day - 1]],
      },
      Every.month => {'type': 'month', 'on': monthOn.code},
      Every.year => {'type': 'year'},
    },
    if (interval != 1) 'interval': interval,
    if (count case final count?) 'until': {'type': 'count', 'times': count},
    if (last case final last?) 'until': {'type': 'date', 'last': '$last'},
  };

  @override
  bool operator ==(Object other) =>
      other is Repeat &&
      other.every == every &&
      other.interval == interval &&
      listEquals(other.weekdays, weekdays) &&
      other.monthOn == monthOn &&
      other.count == count &&
      other.last == last;

  @override
  int get hashCode => Object.hash(
    every,
    interval,
    Object.hashAll(weekdays),
    monthOn,
    count,
    last,
  );
}

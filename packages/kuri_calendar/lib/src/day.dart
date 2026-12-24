/// A date, with no time and no place.
final class Day implements Comparable<Day> {
  /// Days and months past the end go on into what follows: the 32nd of
  /// January is the 1st of February.
  factory Day(int year, int month, int day) =>
      Day.of(DateTime.utc(year, month, day));

  const Day._(this.year, this.month, this.day);

  /// The date [at] is on, as [at] shows it.
  Day.of(DateTime at) : this._(at.year, at.month, at.day);

  /// As calendars write it, `2026-12-24`; [FormatException] for another.
  factory Day.parse(String text) =>
      tryParse(text) ?? (throw FormatException('not a date', text));

  static Day? tryParse(String text) {
    if (!_written.hasMatch(text)) return null;
    final [y, m, d] = [for (final n in text.split('-')) int.parse(n)];
    final day = Day(y, m, d);
    return day.month == m && day.day == d ? day : null;
  }

  static final _written = RegExp(r'^\d{4}-\d\d-\d\d$');

  final int year;
  final int month;
  final int day;

  DateTime get _utc => DateTime.utc(year, month, day);

  /// When it begins on this device.
  DateTime get start => DateTime(year, month, day);

  /// 1 on Mondays, 7 on Sundays.
  int get weekday => _utc.weekday;

  /// How many days its month has.
  int get monthLength => DateTime.utc(year, month + 1, 0).day;

  Day plus(int days) => Day(year, month, day + days);

  /// The same day so many months on, or that month's last.
  Day plusMonths(int months) {
    final first = Day(year, month + months, 1);
    return first.plus(day.clamp(1, first.monthLength) - 1);
  }

  /// The Monday of its week.
  Day get monday => plus(1 - weekday);

  /// How many days it is after [other].
  int since(Day other) => _utc.difference(other._utc).inDays;

  bool operator <(Day other) => compareTo(other) < 0;
  bool operator >(Day other) => compareTo(other) > 0;

  @override
  int compareTo(Day other) => since(other);

  @override
  bool operator ==(Object other) =>
      other is Day &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => '${'$year'.padLeft(4, '0')}-${two(month)}-${two(day)}';
}

String two(int n) => '$n'.padLeft(2, '0');

const minutesOfDay = 24 * 60;

/// What a clock and a calendar on some wall show.
final class Wall implements Comparable<Wall> {
  /// Minutes past the end of the day go on into the next, and those before its
  /// beginning into the one before.
  factory Wall(Day day, int minute) =>
      Wall._(day.plus((minute / minutesOfDay).floor()), minute % minutesOfDay);

  const Wall._(this.day, this.minute);

  /// As [at] shows it.
  Wall.of(DateTime at) : this._(Day.of(at), at.hour * 60 + at.minute);

  /// `2026-12-24T18:00:00`, with or without the seconds.
  factory Wall.parse(String text) {
    final at = _written.firstMatch(text);
    if (at == null) throw FormatException('not a time', text);
    return Wall(Day.parse(at[1]!), int.parse(at[2]!) * 60 + int.parse(at[3]!));
  }

  static final _written = RegExp(r'^(\d{4}-\d\d-\d\d)T(\d\d):(\d\d)(:|$)');

  final Day day;

  /// Of the day, from midnight.
  final int minute;

  Wall plus(int minutes) => Wall(day, minute + minutes);

  /// By how many minutes of the clock it is after [other].
  int since(Wall other) =>
      day.since(other.day) * minutesOfDay + minute - other.minute;

  @override
  int compareTo(Wall other) => since(other);

  @override
  bool operator ==(Object other) =>
      other is Wall && other.day == day && other.minute == minute;

  @override
  int get hashCode => Object.hash(day, minute);

  @override
  String toString() => '${day}T${clock(minute)}:00';
}

/// `18:05`.
String clock(int minute) => '${two(minute ~/ 60)}:${two(minute % 60)}';

/// The minute of the day that was typed: `18:00`, `9：30`, `1830`, `9`. Null
/// for anything else.
int? minuteOf(String typed) {
  final at = _typed.firstMatch(typed.trim());
  if (at == null) return null;
  final hour = int.parse(at[1]!), minute = int.parse(at[2] ?? '0');
  return hour < 24 && minute < 60 ? hour * 60 + minute : null;
}

final _typed = RegExp(r'^(\d{1,2})(?:[:：.]?(\d\d))?$');

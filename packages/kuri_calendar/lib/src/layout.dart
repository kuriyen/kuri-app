// Where what is on goes: on the hours of a day, and on the days of a week.

import 'dart:math';

import 'api.dart';
import 'day.dart';

/// A part of a day that something is on, and which of the columns side by side
/// it has: [column] of [columns].
typedef Slot = ({TimeView time, int from, int to, int column, int columns});

/// The least a block is as high as, in minutes, so that it can be read and
/// pressed.
const leastMinutes = 24;

/// Where on [day] each of [times] is, in minutes from its midnight. Those that
/// overlap are side by side.
List<Slot> slotsOf(Day day, List<TimeView> times) {
  final parts = <(TimeView, int, int)>[];
  for (final time in times) {
    if (time.days != null) continue;
    final (first, last) = time.spans;
    if (day < first || day > last) continue;
    // As the clock shows them, and not as so many minutes have gone by: on a
    // day the clocks are put forward nine is at nine.
    final from = first == day ? Wall.of(time.start).minute : 0;
    final to = last == day && Day.of(time.end) == day
        ? Wall.of(time.end).minute
        : minutesOfDay;
    parts.add((
      time,
      min(from, minutesOfDay - leastMinutes),
      min(max(to, from + leastMinutes), minutesOfDay),
    ));
  }
  parts.sort((a, b) => a.$2 != b.$2 ? a.$2 - b.$2 : b.$3 - a.$3);
  final slots = <Slot>[];
  var from = 0;
  while (from < parts.length) {
    // Those that hang together, one overlapping the next.
    final ends = <int>[];
    final columns = <int>[];
    var end = 0;
    var to = from;
    for (; to < parts.length; to++) {
      final (_, start, stop) = parts[to];
      if (to > from && start >= end) break;
      final free = ends.indexWhere((e) => e <= start);
      if (free < 0) {
        columns.add(ends.length);
        ends.add(stop);
      } else {
        columns.add(free);
        ends[free] = stop;
      }
      end = max(end, stop);
    }
    for (var n = from; n < to; n++) {
      final (time, start, stop) = parts[n];
      slots.add((
        time: time,
        from: start,
        to: stop,
        column: columns[n - from],
        columns: ends.length,
      ));
    }
    from = to;
  }
  return slots;
}

/// Something on some days side by side: from the column [from] to [to], both
/// included, in the row [row].
typedef Strip = ({TimeView time, int from, int to, int row});

/// The rows that [times] take on [days] days from [first].
List<Strip> barsOf(Day first, int days, List<TimeView> times) {
  final parts = <(TimeView, int, int)>[];
  for (final time in times) {
    final (a, b) = time.spans;
    final from = max(a.since(first), 0), to = min(b.since(first), days - 1);
    if (from <= to) parts.add((time, from, to));
  }
  // Those of several days first, so that they are not broken, then whole
  // days, then by the clock.
  int byLength(int a, int b) => (b > 0 ? 1 : 0) - (a > 0 ? 1 : 0);
  parts.sort((a, b) {
    for (final n in [
      a.$2 - b.$2,
      byLength(a.$3 - a.$2, b.$3 - b.$2),
      (a.$1.days == null ? 1 : 0) - (b.$1.days == null ? 1 : 0),
      a.$1.start.compareTo(b.$1.start),
      a.$1.key.compareTo(b.$1.key),
    ]) {
      if (n != 0) return n;
    }
    return 0;
  });
  final ends = <int>[];
  return [
    for (final (time, from, to) in parts)
      (
        time: time,
        from: from,
        to: to,
        row: () {
          final free = ends.indexWhere((e) => e < from);
          if (free < 0) {
            ends.add(to);
            return ends.length - 1;
          }
          ends[free] = to;
          return free;
        }(),
      ),
  ];
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_calendar/src/api.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/layout.dart';

final day = Day(2026, 12, 24);

TimeView at(int from, int to, {String on = 'a'}) => TimeView(
  on: on,
  start: DateTime(2026, 12, 24, 0, from),
  end: DateTime(2026, 12, 24, 0, to),
);

TimeView days(int from, int to, {String on = 'a'}) => TimeView(
  on: on,
  start: day.plus(from).start,
  end: day.plus(to + 1).start,
  days: (day.plus(from), day.plus(to)),
);

void main() {
  test('those that overlap are side by side, and others have the width', () {
    final slots = slotsOf(day, [
      at(540, 600),
      at(570, 660),
      at(600, 630),
      at(700, 760),
    ]);
    expect(
      [for (final s in slots) (s.from, s.column, s.columns)],
      [(540, 0, 2), (570, 1, 2), (600, 0, 2), (700, 0, 1)],
    );
  });

  test('one that goes over midnight is on both days', () {
    final late = at(23 * 60, 26 * 60);
    final [first] = slotsOf(day, [late]);
    expect((first.from, first.to), (23 * 60, minutesOfDay));
    final [second] = slotsOf(day.plus(1), [late]);
    expect((second.from, second.to), (0, 120));
    expect(slotsOf(day.plus(2), [late]), isEmpty);
  });

  test('one that ends at midnight is not on the next day', () {
    final till = at(22 * 60, 24 * 60);
    expect(till.spans, (day, day));
    expect(slotsOf(day.plus(1), [till]), isEmpty);
  });

  test('the shortest can still be pressed, the last of the day too', () {
    final [slot] = slotsOf(day, [at(1435, 1440)]);
    expect(slot.to - slot.from, leastMinutes);
    expect(slot.to, minutesOfDay);
  });

  test('whole days take a row each where they meet', () {
    final bars = barsOf(day, 7, [
      days(0, 0),
      days(-2, 1, on: 'b'),
      days(2, 9, on: 'c'),
      days(8, 9, on: 'd'),
    ]);
    expect(
      [for (final b in bars) (b.time.on, b.from, b.to, b.row)],
      [('b', 0, 1, 0), ('a', 0, 0, 1), ('c', 2, 6, 0)],
    );
  });
}

// The weeks of a month, each day with what is on it, as far as there is room;
// and the days that have something on them, one under the other.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'day.dart';
import 'hours.dart' show BarOf;
import 'layout.dart';
import 'parts.dart';
import 'strings.dart';

class Weeks extends StatelessWidget {
  const Weeks({
    super.key,
    required this.month,
    required this.times,
    required this.today,
    required this.hue,
    required this.chosen,
    required this.onOpen,
    required this.onNew,
    required this.onDay,
  });

  /// Any day of it.
  final Day month;
  final List<TimeView> times;
  final Day today;
  final Color Function(TimeView time) hue;
  final String? chosen;
  final ValueChanged<TimeView> onOpen;
  final ValueChanged<Day> onNew;
  final ValueChanged<Day> onDay;

  /// The first day it shows, and how many weeks.
  static (Day, int) of(Day month) {
    final first = Day(month.year, month.month, 1);
    return (first.monday, ((first.weekday - 1 + first.monthLength) / 7).ceil());
  }

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final wab = WabColors.of(context);
    final (first, weeks) = of(month);
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (var n = 1; n < 8; n++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      words.weekdayShort(n),
                      textAlign: TextAlign.center,
                      style: small(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // On a low screen it scrolls, rather than show no more than a
              // number.
              final height = max(76.0, box.maxHeight / weeks);
              return SingleChildScrollView(
                child: Column(
                  children: [
                    for (var w = 0; w < weeks; w++)
                      SizedBox(
                        height: height,
                        child: _week(
                          context,
                          words,
                          wab,
                          first.plus(w * 7),
                          Size(box.maxWidth, height),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _week(
    BuildContext context,
    CalendarStrings words,
    WabColors wab,
    Day first,
    Size size,
  ) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final top = 26.0 * scale, line = 21.0 * scale;
    final column = size.width / 7;
    final bars = barsOf(first, 7, times);
    final room = max(1, ((size.height - top) / line).floor());
    // Where not all are shown the last line says how many there are.
    int rowsOn(int n) => bars
        .where((bar) => bar.from <= n && n <= bar.to)
        .fold(0, (most, bar) => max(most, bar.row + 1));
    final full = [for (var n = 0; n < 7; n++) rowsOn(n) > room];
    bool shown(Strip bar) =>
        bar.row < room - 1 ||
        bar.row < room &&
            !full.sublist(bar.from, bar.to + 1).any((full) => full);
    // One that is not shown because of one of its days is counted on each.
    for (var more = true; more;) {
      more = false;
      for (final bar in bars) {
        if (shown(bar)) continue;
        for (var n = max(bar.from, 0); n <= min(bar.to, 6); n++) {
          if (!full[n]) full[n] = more = true;
        }
      }
    }
    return Stack(
      children: [
        for (var n = 0; n < 7; n++)
          Positioned(
            left: n * column,
            width: column,
            top: 0,
            bottom: 0,
            child: _day(context, words, wab, first.plus(n)),
          ),
        for (final bar in bars)
          if (shown(bar))
            Positioned(
              left: bar.from * column + 2,
              width: (bar.to - bar.from + 1) * column - 4,
              top: top + bar.row * line,
              height: line - 2,
              child: BarOf(
                time: bar.time,
                hue: hue(bar.time),
                today: today,
                chosen: bar.time.key == chosen,
                onOpen: onOpen,
              ),
            ),
        for (var n = 0; n < 7; n++)
          if (full[n])
            Positioned(
              left: n * column + 2,
              width: column - 4,
              top: top + (room - 1) * line,
              height: line - 2,
              child: Builder(
                builder: (context) {
                  final day = first.plus(n);
                  final hidden = bars
                      .where((b) => b.from <= n && n <= b.to && !shown(b))
                      .length;
                  return InkWell(
                    onTap: () => onDay(day),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        words.more(hidden),
                        semanticsLabel:
                            '${words.longDay(day, today)}: ${words.more(hidden)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small(context).copyWith(fontSize: 12),
                      ),
                    ),
                  );
                },
              ),
            ),
      ],
    );
  }

  Widget _day(
    BuildContext context,
    CalendarStrings words,
    WabColors wab,
    Day day,
  ) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: wab.lineColor, width: 0.6),
        left: BorderSide(
          color: wab.lineColor,
          width: day.weekday == 1 ? 0 : 0.6,
        ),
      ),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            button: true,
            label: '${words.newEvent}: ${words.longDay(day, today)}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onNew(day),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topLeft,
          child: Semantics(
            button: true,
            label: words.longDay(day, today),
            excludeSemantics: true,
            child: InkWell(
              onTap: () => onDay(day),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
                child: Text(
                  day.day == 1 ? words.day(day, day) : '${day.day}',
                  style: TextStyle(
                    fontSize: 13,
                    color: day == today
                        ? wab.sealInkColor
                        : day.month == month.month
                        ? null
                        : wab.mutedColor,
                    fontWeight: day == today ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The days that have something on them, from [first] on.
class Agenda extends StatelessWidget {
  const Agenda({
    super.key,
    required this.first,
    required this.days,
    required this.times,
    required this.now,
    required this.hue,
    required this.chosen,
    required this.onOpen,
    required this.onDay,
  });

  final Day first;
  final int days;
  final List<TimeView> times;
  final DateTime now;
  final Color Function(TimeView time) hue;
  final String? chosen;
  final ValueChanged<TimeView> onOpen;
  final ValueChanged<Day> onDay;

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final today = Day.of(now);
    final on = <(Day, List<TimeView>)>[];
    for (var n = 0; n < days; n++) {
      final day = first.plus(n);
      final its = [
        for (final time in times)
          if (time.spans case (final a, final b) when !(day < a) && !(day > b))
            time,
      ];
      if (its.isNotEmpty) on.add((day, its));
    }
    if (on.isEmpty) {
      return Empty(
        icon: Icons.event_available_outlined,
        title: words.nothing,
        body: words.nothingWhy,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: on.length,
      itemBuilder: (context, n) {
        final (day, its) = on[n];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: InkWell(
                onTap: () => onDay(day),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    day == today
                        ? '${words.today}  ${words.longDay(day, today)}'
                        : words.longDay(day, today),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: day == today
                          ? WabColors.of(context).sealInkColor
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            for (final time in its) _line(context, words, time, day, today),
          ],
        );
      },
    );
  }

  Widget _line(
    BuildContext context,
    CalendarStrings words,
    TimeView time,
    Day day,
    Day today,
  ) {
    final wab = WabColors.of(context);
    final what = time.brief;
    final ink = Tint.of(context, hue(time), time);
    final (first, last) = time.spans;
    final clocks = time.days != null || day != first && day != last
        ? [words.allDay]
        : [
            if (day == first) clock(Wall.of(time.start).minute) else '00:00',
            if (day == last)
              Day.of(time.end) == day
                  ? clock(Wall.of(time.end).minute)
                  : '24:00',
          ];
    final over = !time.end.isAfter(now);
    return Semantics(
      button: what != null,
      selected: time.key == chosen,
      label: spokenOf(words, time, words.when(time, today)),
      excludeSemantics: true,
      onTap: what == null ? null : () => onOpen(time),
      child: InkWell(
        onTap: what == null ? null : () => onOpen(time),
        child: Container(
          color: time.key == chosen
              ? wab.lineColor.withValues(alpha: 0.25)
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 56 * MediaQuery.textScalerOf(context).scale(1),
                  child: Text(clocks.join('\n'), style: small(context)),
                ),
                Container(width: 3, color: ink.edge),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (what?.private ?? false)
                            const Padding(
                              padding: EdgeInsets.only(right: 4),
                              child: Icon(Icons.lock_outline, size: 14),
                            ),
                          Expanded(
                            child: Text(
                              titleOf(words, time),
                              style: ink
                                  .style(size: 15)
                                  .copyWith(
                                    color: over ? wab.mutedColor : null,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      if (what != null &&
                          (what.place.isNotEmpty ||
                              what.invited && what.answer != Reply.yes))
                        Text(
                          [
                            if (what.place.isNotEmpty) what.place,
                            if (what.invited && what.answer != Reply.yes)
                              words.replied(what.answer),
                          ].join(' · '),
                          style: small(context),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

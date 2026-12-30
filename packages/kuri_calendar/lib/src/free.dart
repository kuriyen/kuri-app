// When those who are invited are busy, and the next time that all are free.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'calendars.dart';
import 'day.dart';
import 'parts.dart';
import 'rooms.dart';
import 'strings.dart';

/// Whether someone who is busy so is at [start] to [end]: null for no, or
/// whether they are for sure. What is only within [but], when the event is now,
/// is the event itself.
bool? busyAt(
  List<BusyTime> busy,
  DateTime start,
  DateTime end, {
  (DateTime, DateTime)? but,
}) {
  bool? is_;
  for (final time in busy) {
    if (!time.start.isBefore(end) || !time.end.isAfter(start)) continue;
    if (but case (
      final from,
      final to,
    ) when !time.start.isBefore(from) && !time.end.isAfter(to)) {
      continue;
    }
    if (time.sure) return true;
    is_ = false;
  }
  return is_;
}

/// The first time from [from] on that is [minutes] long, from 9 to 18 on a
/// weekday, and at which none of [all] is busy, but with the event itself,
/// which is at [but] now; null if none is in two weeks.
Wall? nextFree(
  Iterable<List<BusyTime>> all,
  Wall from,
  int minutes, {
  (DateTime, DateTime)? but,
}) {
  const step = 30, open = 9 * 60, shut = 18 * 60;
  if (minutes > shut - open) return null;
  for (var n = 0; n < 14; n++) {
    final day = from.day.plus(n);
    if (day.weekday > 5) continue;
    final first = n == 0 ? max(open, (from.minute / step).ceil() * step) : open;
    for (var at = first; at + minutes <= shut; at += step) {
      final start = localOf(Wall(day, at)),
          end = localOf(Wall(day, at + minutes));
      if (all.every((busy) => busyAt(busy, start, end, but: but) == null)) {
        return Wall(day, at);
      }
    }
  }
  return null;
}

/// The instant the clocks here show [wall].
DateTime localOf(Wall wall) =>
    DateTime(wall.day.year, wall.day.month, wall.day.day, 0, wall.minute);

/// How busy [dots] are on the day of [start], as the clocks here show it.
class FreeList extends StatefulWidget {
  const FreeList({
    super.key,
    required this.calendars,
    required this.dots,
    required this.start,
    required this.end,
    required this.onTime,
    this.but,
    this.rooms = const [],
    this.findTime,
    this.event,
  });

  final Calendars calendars;
  final List<String> dots;

  /// Which have to be free as well, and are not told of here.
  final List<String> rooms;

  /// Finds a time in place of [nextFree]; and what it is about.
  final FindTime? findTime;
  final ({String calendar, String event})? event;
  final Wall start;
  final Wall end;
  final (DateTime, DateTime)? but;
  final ValueChanged<Wall> onTime;

  @override
  State<FreeList> createState() => _FreeListState();
}

class _FreeListState extends State<FreeList> {
  Map<String, List<BusyTime>?>? _busy;
  int _asked = 0;
  bool _finding = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(FreeList old) {
    super.didUpdateWidget(old);
    if (old.start.day != widget.start.day ||
        old.end.day != widget.end.day ||
        old.dots.join(' ') != widget.dots.join(' ')) {
      _read();
    }
  }

  Future<Map<String, List<BusyTime>?>> _ask(
    Day first,
    Day last, {
    List<String> also = const [],
  }) => widget.calendars.client.busy(
    [...also, ...widget.dots].take(maxDots).toList(),
    first,
    last,
    zone: widget.calendars.host.zone,
  );

  Future<void> _read() async {
    final mine = ++_asked;
    // No more than may be asked of; the rest of a very long one is not told.
    final first = widget.start.day;
    final last = widget.end.day.since(first) > 30
        ? first.plus(30)
        : widget.end.day;
    try {
      final busy = await _ask(first, last);
      if (mounted && mine == _asked) setState(() => _busy = busy);
    } on BackendError {
      // It is said of nobody, then.
      if (mounted && mine == _asked) setState(() => _busy = null);
    }
  }

  Future<void> _find() async {
    final words = CalendarStrings.of(context);
    setState(() => _finding = true);
    try {
      final now = Wall.of(widget.calendars.now());
      final from = widget.start.compareTo(now) < 0 ? now : widget.start;
      if (widget.findTime case final find?) {
        final at = await find(
          context,
          dots: [...widget.dots, ...widget.rooms],
          from: localOf(from),
          minutes: widget.end.since(widget.start),
          event: widget.event,
        );
        if (at != null && mounted) widget.onTime(Wall.of(at.toLocal()));
        return;
      }
      final busy = await _ask(from.day, from.day.plus(14), also: widget.rooms);
      if (!mounted) return;
      final at = nextFree(
        busy.values.nonNulls,
        from,
        widget.end.since(widget.start),
        but: widget.but,
      );
      if (at == null) {
        tell(context, words.noneFree);
      } else {
        widget.onTime(at);
      }
    } on BackendError catch (e) {
      if (mounted) tellTrouble(context, e);
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final wab = WabColors.of(context);
    final names = widget.calendars.names;
    final start = localOf(widget.start), end = localOf(widget.end);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final dot in widget.dots.take(maxDots))
          () {
            final known = _busy?.containsKey(dot) ?? false;
            final busy = _busy?[dot];
            final is_ = busy == null
                ? null
                : busyAt(busy, start, end, but: widget.but);
            final says = !known
                ? ''
                : busy == null
                ? words.notShown
                : switch (is_) {
                    null => words.isFree,
                    true => words.isBusy,
                    false => words.mayBeBusy,
                  };
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: MergeSemantics(
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        names.of(dot),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 14,
                        child: CustomPaint(
                          painter: _DayBar(
                            day: widget.start.day,
                            busy: busy ?? const [],
                            start: start,
                            end: end,
                            line: wab.lineColor,
                            ink: wab.mutedColor,
                            mark: is_ == true
                                ? wab.sealInkColor
                                : wab.textColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 104,
                      child: Text(
                        says,
                        style: small(context).copyWith(
                          color: is_ == true ? wab.sealInkColor : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }(),
        TextButton.icon(
          onPressed: _finding ? null : _find,
          icon: const Icon(Icons.search, size: 18),
          label: Text(words.findFree),
        ),
      ],
    );
  }
}

/// A day from 7 to 21: when someone is busy, and when the event would be.
class _DayBar extends CustomPainter {
  _DayBar({
    required this.day,
    required this.busy,
    required this.start,
    required this.end,
    required this.line,
    required this.ink,
    required this.mark,
  });

  final Day day;
  final List<BusyTime> busy;
  final DateTime start;
  final DateTime end;
  final Color line;
  final Color ink;
  final Color mark;

  static const _from = 7 * 60, _to = 21 * 60;

  @override
  void paint(Canvas canvas, Size size) {
    double x(DateTime at) {
      final wall = Wall.of(at);
      final minute = wall.minute + wall.day.since(day) * minutesOfDay;
      return ((minute - _from) / (_to - _from)).clamp(0.0, 1.0) * size.width;
    }

    final middle = size.height / 2;
    canvas.drawLine(
      Offset(0, middle),
      Offset(size.width, middle),
      Paint()..color = line,
    );
    for (final time in busy) {
      canvas.drawRect(
        Rect.fromLTRB(x(time.start), 3, x(time.end), size.height - 3),
        Paint()..color = ink.withValues(alpha: time.sure ? 0.7 : 0.35),
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(x(start), 1, x(end), size.height - 1),
      Paint()
        ..color = mark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_DayBar old) => true;
}

// The hours of a day, or of some days side by side, and what is on them.

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'day.dart';
import 'layout.dart';
import 'parts.dart';
import 'strings.dart';

/// To how many minutes what is drawn by hand keeps.
const _step = 15;
const _labels = 52.0;
const _barHeight = 22.0;

class Hours extends StatefulWidget {
  const Hours({
    super.key,
    required this.days,
    required this.times,
    required this.now,
    required this.hue,
    required this.chosen,
    required this.onOpen,
    required this.onNew,
    required this.onDay,
    required this.onMoved,
  });

  final List<Day> days;
  final List<TimeView> times;
  final DateTime now;
  final Color Function(TimeView time) hue;

  /// The key of the one that is open.
  final String? chosen;
  final ValueChanged<TimeView> onOpen;

  /// Something new is to be from one time to another, or with no end given, or
  /// on all of a day.
  final void Function(Wall start, {Wall? end, bool allDay}) onNew;
  final ValueChanged<Day> onDay;

  /// It was drawn to begin [start] minutes later and to end [end] minutes
  /// later; whether it will.
  final Future<void> Function(TimeView time, int start, int end) onMoved;

  @override
  State<Hours> createState() => _HoursState();
}

/// What is being drawn: [time] moved, or something new.
typedef _Drawn = ({TimeView? time, Wall start, Wall end});

class _HoursState extends State<Hours> {
  final _scroll = ScrollController();
  bool _placed = false;
  bool _all = false;
  _Drawn? _drawn;

  /// Where the drawing began: on which quarter, or, of something that is
  /// moved, where on the screen; and by how many minutes it is moved so far.
  Wall? _from;
  Offset _grip = Offset.zero;
  int _by = 0;

  /// It was let go, and is on its way.
  bool _settling = false;

  double get _hour =>
      48 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// At first the morning is in sight, or now, if it is one of the days.
  void _place(double height) {
    if (_placed) return;
    _placed = true;
    final today = widget.days.contains(Day.of(widget.now));
    final minute = today ? max(0, Wall.of(widget.now).minute - 120) : 8 * 60;
    final to = min(minute, 8 * 60 + (today ? minutesOfDay : 0)) / 60 * _hour;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(to.clamp(0, _scroll.position.maxScrollExtent));
    });
  }

  Wall _wallAt(Offset at, double column, {int step = _step}) {
    final n = (at.dx / column).floor().clamp(0, widget.days.length - 1);
    final minute = at.dy / _hour * 60;
    return Wall(
      widget.days[n],
      ((minute / step).floor() * step).clamp(0, minutesOfDay - step),
    );
  }

  static final _mouse = {PointerDeviceKind.mouse, PointerDeviceKind.stylus};

  Widget _drawable({
    required Widget child,
    required void Function(DragStartDetails) start,
    required void Function(DragUpdateDetails) update,
    required VoidCallback end,
  }) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    // A finger scrolls; only what has a pointer draws.
    gestures: {
      PanGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
            () => PanGestureRecognizer(supportedDevices: _mouse),
            (r) => r
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = start
              ..onUpdate = update
              ..onEnd = ((_) => end())
              ..onCancel = () {
                if (!_settling) setState(() => _drawn = null);
              },
          ),
    },
    child: child,
  );

  Future<void> _moved(TimeView time, int start, int end) async {
    if (start == 0 && end == 0) return setState(() => _drawn = null);
    _settling = true;
    try {
      await widget.onMoved(time, start, end);
    } finally {
      _settling = false;
      if (mounted) setState(() => _drawn = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final wab = WabColors.of(context);
    final today = Day.of(widget.now);
    final bars = barsOf(widget.days.first, widget.days.length, [
      for (final t in widget.times)
        if (t.days != null) t,
    ]);
    return LayoutBuilder(
      builder: (context, box) {
        _place(box.maxHeight);
        final column = (box.maxWidth - _labels) / widget.days.length;
        return Column(
          children: [
            if (widget.days.length > 1)
              Row(
                children: [
                  const SizedBox(width: _labels),
                  for (final day in widget.days)
                    Expanded(child: _head(context, words, wab, day, today)),
                ],
              ),
            _allDay(context, words, wab, bars, column, today),
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: SizedBox(
                    height: 24 * _hour,
                    child: Row(
                      children: [
                        SizedBox(
                          width: _labels,
                          child: ExcludeSemantics(
                            child: Stack(
                              children: [
                                for (var h = 1; h < 24; h++)
                                  Positioned(
                                    top: h * _hour - 8,
                                    right: 8,
                                    child: Text(
                                      clock(h * 60),
                                      style: small(
                                        context,
                                      ).copyWith(fontSize: 11),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(child: _field(context, words, wab, column)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _head(
    BuildContext context,
    CalendarStrings words,
    WabColors wab,
    Day day,
    Day today,
  ) => Semantics(
    button: true,
    label: words.longDay(day, today),
    excludeSemantics: true,
    child: InkWell(
      onTap: () => widget.onDay(day),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Text(words.weekdayShort(day.weekday), style: small(context)),
            Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 18,
                color: day == today ? wab.sealInkColor : null,
                fontWeight: day == today ? FontWeight.w700 : null,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Whole days, above the hours.
  Widget _allDay(
    BuildContext context,
    CalendarStrings words,
    WabColors wab,
    List<Strip> bars,
    double column,
    Day today,
  ) {
    const few = 3;
    final rows = bars.fold(0, (n, bar) => max(n, bar.row + 1));
    final folded = rows > few && !_all;
    final shown = folded ? few - 1 : rows;
    final hidden = bars.where((bar) => bar.row >= shown).length;
    final lines = max(1, folded ? few : rows + (rows > few ? 1 : 0));
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: wab.lineColor),
          bottom: BorderSide(color: wab.lineColor),
        ),
      ),
      constraints: const BoxConstraints(maxHeight: 200),
      child: SingleChildScrollView(
        child: SizedBox(
          height: lines * _barHeight + 6,
          child: Row(
            children: [
              SizedBox(
                width: _labels,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8, top: 5),
                  child: Text(
                    words.allDay,
                    textAlign: TextAlign.right,
                    style: small(context).copyWith(fontSize: 11),
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    for (final (n, day) in widget.days.indexed)
                      Positioned(
                        left: n * column,
                        width: column,
                        top: 0,
                        bottom: 0,
                        child: Semantics(
                          button: true,
                          label:
                              '${words.newEvent}: ${words.allDay}, '
                              '${words.longDay(day, today)}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                widget.onNew(Wall(day, 0), allDay: true),
                          ),
                        ),
                      ),
                    for (final bar in bars)
                      if (bar.row < shown)
                        Positioned(
                          left: bar.from * column + 1,
                          width: (bar.to - bar.from + 1) * column - 3,
                          top: bar.row * _barHeight + 2,
                          height: _barHeight - 2,
                          child: BarOf(
                            time: bar.time,
                            hue: widget.hue(bar.time),
                            today: today,
                            chosen: bar.time.key == widget.chosen,
                            onOpen: widget.onOpen,
                          ),
                        ),
                    if (rows > few)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: shown * _barHeight + 2,
                        height: _barHeight,
                        child: InkWell(
                          onTap: () => setState(() => _all = !_all),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              _all ? words.close : words.more(hidden),
                              style: small(context).copyWith(fontSize: 12),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    BuildContext context,
    CalendarStrings words,
    WabColors wab,
    double column,
  ) {
    final now = Wall.of(widget.now);
    final at = widget.days.indexOf(now.day);
    return Stack(
      children: [
        Positioned.fill(
          child: _drawable(
            start: (d) {
              if (_settling) return;
              final from = _from = _wallAt(d.localPosition, column);
              setState(
                () => _drawn = (time: null, start: from, end: from.plus(_step)),
              );
            },
            update: (d) {
              if ((_drawn, _from) case (
                (time: null, :final start, end: _),
                final from?,
              )) {
                final to = _wallAt(
                  Offset(
                    (widget.days.indexOf(start.day) + 0.5) * column,
                    d.localPosition.dy,
                  ),
                  column,
                );
                setState(
                  () => _drawn = to.compareTo(from) < 0
                      ? (time: null, start: to, end: from.plus(_step))
                      : (time: null, start: from, end: to.plus(_step)),
                );
              }
            },
            end: () {
              if (_drawn case (time: null, :final start, :final end)) {
                widget.onNew(start, end: end);
              }
              setState(() => _drawn = null);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (d) =>
                  widget.onNew(_wallAt(d.localPosition, column, step: 30)),
              child: CustomPaint(
                painter: _Lines(wab.lineColor, _hour, widget.days.length),
              ),
            ),
          ),
        ),
        for (final (n, day) in widget.days.indexed)
          for (final (slot, key) in _keyed(slotsOf(day, widget.times)))
            Positioned(
              key: ValueKey('$day $key'),
              left: n * column + slot.column * (column - 6) / slot.columns + 1,
              width: max(8, (column - 6) / slot.columns - 2),
              top: slot.from / 60 * _hour + 1,
              height: (slot.to - slot.from) / 60 * _hour - 2,
              child: _block(context, words, slot, day, column),
            ),
        if (_drawn case final drawn?)
          for (final (n, day) in widget.days.indexed)
            if (!(day < drawn.start.day) && !(day > drawn.end.day))
              _shadow(words, wab, drawn, n, day, column),
        if (at >= 0)
          Positioned(
            left: at * column,
            width: column,
            top: now.minute / 60 * _hour - 1,
            child: IgnorePointer(
              child: Container(height: 2, color: wab.sealInkColor),
            ),
          ),
      ],
    );
  }

  /// Where what is drawn would be.
  Widget _shadow(
    CalendarStrings words,
    WabColors wab,
    _Drawn drawn,
    int n,
    Day day,
    double column,
  ) {
    final from = day == drawn.start.day ? drawn.start.minute : 0;
    final to = day == drawn.end.day ? drawn.end.minute : minutesOfDay;
    if (to <= from) return const SizedBox.shrink();
    return Positioned(
      left: n * column + 1,
      width: column - 6,
      top: from / 60 * _hour,
      height: (to - from) / 60 * _hour,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: wab.backgroundColor.withValues(alpha: 0.85),
            border: Border.all(color: wab.textColor, width: 1.5),
          ),
          child: Text(
            '${clock(drawn.start.minute)} – ${clock(drawn.end.minute)}',
            overflow: TextOverflow.clip,
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }

  Widget _block(
    BuildContext context,
    CalendarStrings words,
    Slot slot,
    Day day,
    double column,
  ) {
    final time = slot.time;
    final tint = Tint.of(context, widget.hue(time), time);
    final height = (slot.to - slot.from) / 60 * _hour - 2;
    final today = Day.of(widget.now);
    final when = words.when(time, today);
    final what = time.brief;
    final tall = height > 34 * MediaQuery.textScalerOf(context).scale(1);
    final hours =
        '${clock(Wall.of(time.start).minute)} – '
        '${clock(Wall.of(time.end).minute)}';
    final Widget box = Semantics(
      button: what != null,
      selected: time.key == widget.chosen,
      label: spokenOf(words, time, when),
      excludeSemantics: true,
      onTap: what == null ? null : () => widget.onOpen(time),
      child: Tooltip(
        message: '${titleOf(words, time)}\n$when',
        waitDuration: const Duration(milliseconds: 600),
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: what == null ? null : () => widget.onOpen(time),
            child: tint.box(
              context,
              chosen: time.key == widget.chosen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 1, 1, 0),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxHeight: double.infinity,
                  child: ClipRect(
                    child: SizedBox(
                      height: max(0, height - 3),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            if (what?.private ?? false)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Icon(
                                  Icons.lock_outline,
                                  size: 12,
                                  color: tint.text,
                                ),
                              ),
                            TextSpan(
                              text: titleOf(words, time),
                              style: tint.style(strong: what != null),
                            ),
                            TextSpan(
                              text:
                                  '${tall ? '\n' : '  '}$hours'
                                  '${what == null || what.place.isEmpty ? '' : '\n${what.place}'}',
                              style: tint.style(size: 11),
                            ),
                          ],
                        ),
                        overflow: TextOverflow.clip,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // Something set by the clock of another place is moved by as much there.
    if (what == null || !what.change) return box;
    final start = Wall.of(time.start), end = Wall.of(time.end);
    Widget drawn({required Widget child, required bool resize}) => _drawable(
      start: (d) {
        if (_settling) return;
        _grip = d.globalPosition;
        _by = 0;
        setState(() => _drawn = (time: time, start: start, end: end));
      },
      update: (d) {
        if (_settling || _drawn?.time != time) return;
        final off = d.globalPosition - _grip;
        final minutes = (off.dy / _hour * 60 / _step).round() * _step;
        final days = resize ? 0 : (off.dx / column).round();
        _by = minutes + days * minutesOfDay;
        if (resize) _by = max(_by, _step - end.since(start));
        setState(
          () => _drawn = (
            time: time,
            start: resize ? start : start.plus(_by),
            end: end.plus(_by),
          ),
        );
      },
      end: () {
        if (_drawn?.time == time) _moved(time, resize ? 0 : _by, _by);
      },
      child: child,
    );
    return Stack(
      children: [
        Positioned.fill(child: drawn(child: box, resize: false)),
        if (time.spans.$2 == day && height > 20)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 6,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeUpDown,
              child: drawn(child: const SizedBox.expand(), resize: true),
            ),
          ),
      ],
    );
  }
}

class _Lines extends CustomPainter {
  _Lines(this.color, this.hour, this.columns);

  final Color color;
  final double hour;
  final int columns;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 0.6;
    final half = Paint()
      ..color = color.withValues(alpha: 0.2)
      ..strokeWidth = 0.6;
    for (var h = 0; h < 24; h++) {
      if (h > 0) {
        canvas.drawLine(
          Offset(0, h * hour),
          Offset(size.width, h * hour),
          line,
        );
      }
      final y = (h + 0.5) * hour;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), half);
    }
    for (var n = 0; n < columns; n++) {
      final x = n * size.width / columns;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
  }

  @override
  bool shouldRepaint(_Lines old) =>
      old.color != color || old.hour != hour || old.columns != columns;
}

/// Something that is on in one line, as whole days and the days of a month
/// have it.
class BarOf extends StatelessWidget {
  const BarOf({
    super.key,
    required this.time,
    required this.hue,
    required this.today,
    required this.chosen,
    required this.onOpen,
  });

  final TimeView time;
  final Color hue;
  final Day today;
  final bool chosen;
  final ValueChanged<TimeView> onOpen;

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final tint = Tint.of(context, hue, time);
    final open = time.brief == null ? null : () => onOpen(time);
    final (first, last) = time.spans;
    return Semantics(
      button: open != null,
      selected: chosen,
      label: spokenOf(words, time, words.when(time, today)),
      excludeSemantics: true,
      onTap: open,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: open,
          child: tint.box(
            context,
            chosen: chosen,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.centerLeft,
              child: Text(
                time.days == null && first == last
                    ? '${clock(Wall.of(time.start).minute)} ${titleOf(words, time)}'
                    : titleOf(words, time),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tint.style(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// With what tells each apart: two of which only the times are known may be on
/// at the same.
Iterable<(Slot, String)> _keyed(Iterable<Slot> slots) sync* {
  final seen = <String, int>{};
  for (final slot in slots) {
    final key = slot.time.key;
    final n = seen.update(key, (n) => n + 1, ifAbsent: () => 0);
    yield (slot, n == 0 ? key : '$key $n');
  }
}

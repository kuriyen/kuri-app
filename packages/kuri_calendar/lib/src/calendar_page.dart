// The calendar's page: some days, by the hour, by the week, by the month or as
// a list, and beside them the calendars and the event that is open. Which, is
// the app's place: `week/2026-12-24`, or `e/CALENDAR/EVENT/2026-12-24`.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'calendars.dart';
import 'coming.dart';
import 'day.dart';
import 'event_form.dart';
import 'event_panel.dart';
import 'hours.dart';
import 'parts.dart';
import 'rooms.dart';
import 'side.dart';
import 'strings.dart';
import 'weeks.dart';
import 'when.dart';

/// From this width on the calendars stand beside the days, and from the
/// second on an open event does too.
const besideWidth = 760.0;
const threeWidth = 1080.0;
const _sideWidth = 252.0;
const _panelWidth = 360.0;

enum Shape {
  day,
  week,
  month,
  list;

  /// How many days a list has.
  static const listed = 30;
}

/// The place of an event at the time that begins on [on].
String placeOf(String calendar, String event, [Day? on]) => [
  'e',
  Uri.encodeComponent(calendar),
  Uri.encodeComponent(event),
  if (on != null) '$on',
].join('/');

/// What a place names.
sealed class Place {
  const Place();

  static Place read(String place) {
    final parts = place.split('/');
    String part(int n) {
      try {
        return Uri.decodeComponent(parts[n]);
      } on ArgumentError {
        return parts[n];
      }
    }

    if (parts.first == 'e' && parts.length >= 3) {
      return AtEvent(
        part(1),
        part(2),
        parts.length > 3 ? Day.tryParse(parts[3]) : null,
      );
    }
    final shape = Shape.values.asNameMap()[parts.first];
    return AtDays(shape, parts.length > 1 ? Day.tryParse(parts[1]) : null);
  }
}

final class AtEvent extends Place {
  const AtEvent(this.calendar, this.event, this.on);
  final String calendar;
  final String event;
  final Day? on;
}

final class AtDays extends Place {
  const AtDays(this.shape, this.day);
  final Shape? shape;
  final Day? day;
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({
    super.key,
    required this.calendars,
    required this.coming,
    required this.who,
    this.withEvent,
    this.rooms,
    this.findTime,
  });

  final Calendars calendars;
  final Coming coming;
  final Who who;
  final WithEvent? withEvent;
  final Rooms? rooms;
  final FindTime? findTime;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  Calendars get _calendars => widget.calendars;
  Host get _host => _calendars.host;

  /// What is behind an event that is open, too.
  Shape? _shape;
  late Day _day = _calendars.today;

  /// The person said which day; an event that is come to from elsewhere does,
  /// too.
  bool _placed = false;

  /// The event was opened from these days.
  bool _fromDays = false;
  Timer? _clock;

  static const _key = 'shape';

  @override
  void initState() {
    super.initState();
    _host.seen.addListener(_look);
    _host.place.addListener(_come);
    _come();
    unawaited(_readShape());
    _tick();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.coming.telling = tellingOf(CalendarStrings.of(context), _calendars);
  }

  @override
  void dispose() {
    _host.seen.removeListener(_look);
    _host.place.removeListener(_come);
    _clock?.cancel();
    super.dispose();
  }

  /// The line of now goes on with the minutes.
  void _tick() {
    final now = _calendars.now();
    _clock = Timer(Duration(seconds: 60 - now.second), () {
      if (mounted) setState(_tick);
    });
  }

  Future<void> _readShape() async {
    final kept = Shape.values.asNameMap()[await _host.kept(_key)];
    if (kept != null && _shape == null && mounted) {
      setState(() => _shape = kept);
    }
  }

  void _look() {
    if (_host.seen.value) _calendars.look();
  }

  void _come() {
    if (Place.read(_host.place.value) case AtDays(:final shape, :final day)) {
      _fromDays = false;
      if (shape != null) _shape = shape;
      if (day != null) {
        _day = day;
        _placed = true;
      }
    }
    if (mounted) setState(() {});
  }

  void _to({Shape? shape, Day? day, bool replace = false}) {
    final to = shape ?? _shape ?? _usual;
    if (shape != null) unawaited(_host.keep(_key, shape.name));
    _host.go('${to.name}/${day ?? _day}', replace: replace);
  }

  /// Where nothing was chosen.
  Shape get _usual => _narrow ? Shape.list : Shape.week;
  bool _narrow = false;

  void _open(TimeView time) {
    final what = time.brief;
    if (what == null) return;
    _fromDays = true;
    _placed = true;
    // From one to the next, back leads to the days.
    final open = Place.read(_host.place.value) is AtEvent;
    _host.go(placeOf(what.calendar, what.event, what.date), replace: open);
  }

  void _close() {
    if (_fromDays) {
      _fromDays = false;
      _host.back();
    } else {
      _to(replace: true);
    }
  }

  /// From which day to which is shown.
  (Day, Day) _window(Shape shape) => switch (shape) {
    Shape.day => (_day, _day),
    Shape.week when _narrow => (_day, _day.plus(2)),
    Shape.week => (_day.monday, _day.monday.plus(6)),
    Shape.month => () {
      final (first, weeks) = Weeks.of(_day);
      return (first, first.plus(weeks * 7 - 1));
    }(),
    Shape.list => (_day, _day.plus(Shape.listed - 1)),
  };

  void _turn(Shape shape, int by) => _to(
    day: switch (shape) {
      Shape.day => _day.plus(by),
      Shape.week => _day.plus(by * (_narrow ? 3 : 7)),
      Shape.month => _day.plusMonths(by),
      Shape.list => _day.plus(by * Shape.listed),
    },
  );

  Future<void> _new({
    Wall? start,
    Wall? end,
    bool allDay = false,
    What? like,
    List<String> guests = const [],
  }) async {
    if (_calendars.writable.isEmpty) return;
    final now = Wall.of(_calendars.now());
    // On the day that is looked at, from the next half hour on.
    final from =
        start ??
        Wall(
          _day == now.day || !_placed ? now.day : _day,
          _day == now.day || !_placed ? (now.minute ~/ 30 + 1) * 30 : 9 * 60,
        );
    final made = await makeEvent(
      context,
      calendars: _calendars,
      who: widget.who,
      rooms: widget.rooms,
      findTime: widget.findTime,
      from: (
        what:
            like ??
            What(
              when: allDay
                  ? Whole(from.day, (end ?? from).day)
                  : Timed(from, end ?? from.plus(30), _host.zone),
              remind: [allDay ? 900 : defaultReminder],
            ),
        guests: guests,
        calendar: null,
      ),
    );
    if (made == null || !mounted) return;
    _asked(made);
    // It may be on days that are not shown.
    final day = made.event.what.when.first;
    final (first, last) = _window(_shape ?? _usual);
    if (day < first || day > last) _to(day: day);
  }

  Future<void> _edit(EventView event, Day on) async {
    final done = await changeEvent(
      context,
      calendars: _calendars,
      who: widget.who,
      event: event,
      on: on,
      rooms: widget.rooms,
      findTime: widget.findTime,
    );
    if (done == null || !mounted) return;
    _along(event, done.event, on);
    _asked(done);
  }

  /// The shell says what becomes of the rooms that are asked: its own part of
  /// the page may not be in sight.
  void _asked(Written written) {
    final rooms = widget.rooms;
    final event = written.event;
    if (rooms == null || !written.asks) return;
    if (!event.event.guests.any(rooms.has)) return;
    rooms.asked(context, (
      calendar: event.calendar,
      event: event.id,
      on: written.on == null ? null : '${written.on}',
    ));
  }

  /// The one that is open may be another event now, or at another time:
  /// [event] was changed at the time [on], and is [done] from there on.
  void _along(EventView event, EventView done, Day on) {
    final open = Place.read(_host.place.value);
    if (open is! AtEvent ||
        open.calendar != event.calendar ||
        open.event != event.id) {
      return;
    }
    final at = open.on ?? on;
    // Before that it is as it was.
    if (done.id != event.id && at < on) return;
    final still =
        done.apart.contains(at) ||
        (done.event.repeat?.dates(done.event.what.when.first) ?? const [])
            .takeWhile((day) => !(day > at))
            .contains(at);
    final to = placeOf(
      done.calendar,
      done.id,
      done.repeats
          ? still
                ? at
                : done.event.what.when.first
          : null,
    );
    if (to != _host.place.value) _host.go(to, replace: true);
  }

  void _copy(EventView event) => unawaited(
    _new(
      like: event.what,
      guests: [
        for (final dot in event.event.guests)
          if (!_calendars.names.isMe(dot)) dot,
      ],
    ),
  );

  /// It was drawn elsewhere: [start] and [end] are by how many minutes.
  Future<void> _moved(TimeView time, int start, int end) async {
    final what = time.brief!;
    final words = CalendarStrings.of(context);
    try {
      final event = await _calendars.client.get(
        what.calendar,
        what.event,
        on: what.date,
      );
      if (!mounted || event.what.when is! Timed) return;
      final was = event.what;
      final when = was.when as Timed;
      final now = was.copy(
        when: Timed(when.start.plus(start), when.end.plus(end), when.zone),
      );
      if ((now.when as Timed).minutes <= 0) return;
      var scope = Scope.all;
      if (event.repeats) {
        final asked = await askScope(
          context,
          words.whichTimes,
          among: [
            Scope.one,
            if (what.date != event.event.what.when.first) Scope.from,
            Scope.all,
          ],
        );
        if (asked == null || !mounted) return;
        scope = asked;
      }
      final done = await _calendars.change(
        event,
        eventOf(event, was, now, scope: scope, on: what.date),
        id: newId(),
        scope: scope,
        on: what.date,
      );
      if (done != null && mounted) {
        _along(event, done, what.date);
        final on = event.repeats && scope == Scope.one ? what.date : null;
        _asked((event: done, asks: true, on: on));
      }
      // It is drawn where it was until it is read again.
      await _calendars.settled();
    } on BackendError catch (e) {
      if (mounted) tellTrouble(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_calendars, _calendars.names, widget.coming]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        _narrow = width < besideWidth;
        final shape = _shape ?? _usual;
        final place = Place.read(_host.place.value);
        final panel = place is AtEvent
            ? EventPanel(
                key: ValueKey(_host.place.value),
                calendars: _calendars,
                calendar: place.calendar,
                event: place.event,
                on: place.on,
                onClose: _close,
                onEdit: _edit,
                onCopy: _copy,
                withEvent: widget.withEvent,
                rooms: widget.rooms,
                onFound: _placed
                    ? null
                    : (day) => setState(() {
                        _day = day;
                        _placed = true;
                      }),
              )
            : null;
        if (panel != null && _narrow) return panel;
        final (first, last) = _window(shape);
        _sheetNow = _calendars.open(first, last);
        final days = Column(
          children: [
            _bar(context, shape, first, last),
            _band(context),
            Expanded(
              child: _days(
                context,
                shape,
                first,
                last,
                place is AtEvent ? _keyOf(place) : null,
              ),
            ),
          ],
        );
        if (_narrow) return days;
        final line = VerticalDivider(
          width: 1,
          color: WabColors.of(context).lineColor,
        );
        final side = Apart(
          child: _side(shape == Shape.month ? null : (first, last)),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (panel == null || width >= threeWidth) ...[
              SizedBox(width: _sideWidth, child: side),
              line,
            ],
            Expanded(child: Apart(child: days)),
            if (panel != null) ...[
              line,
              SizedBox(
                width: _panelWidth,
                child: Apart(child: panel),
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _side((Day, Day)? shown, {VoidCallback? then}) => Side(
    calendars: _calendars,
    coming: widget.coming,
    who: widget.who,
    day: _day,
    shown: shown,
    onDay: (day) {
      then?.call();
      _to(day: day);
    },
    onOpen: (time) {
      then?.call();
      _open(time);
    },
  );

  Widget _bar(BuildContext context, Shape shape, Day first, Day last) {
    final words = CalendarStrings.of(context);
    final today = _calendars.today;
    final title = switch (shape) {
      Shape.month => words.month(_day.year, _day.month),
      Shape.day => words.longDay(_day, today),
      _ when _narrow || shape == Shape.week && first.month == last.month =>
        words.month(first.year, first.month),
      _ => words.days(first, last, today),
    };
    String name(Shape shape) => switch (shape) {
      Shape.day => words.byDay,
      Shape.week => _narrow ? words.byDays : words.byWeek,
      Shape.month => words.byMonth,
      Shape.list => words.byList,
    };
    final turn = [
      IconButton(
        tooltip: words.earlier,
        icon: const Icon(Icons.chevron_left),
        onPressed: () => _turn(shape, -1),
      ),
      IconButton(
        tooltip: words.later,
        icon: const Icon(Icons.chevron_right),
        onPressed: () => _turn(shape, 1),
      ),
    ];
    final titleText = Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final roomy =
            box.maxWidth >= 720 * MediaQuery.textScalerOf(context).scale(1);
        return Bar(
          title: Row(
            children: [
              if (roomy)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: OutlinedButton(
                    onPressed: () => _to(day: today),
                    child: Text(words.today),
                  ),
                )
              else
                IconButton(
                  tooltip: words.today,
                  icon: const Icon(Icons.today_outlined),
                  onPressed: () => _to(day: today),
                ),
              ...turn,
              const SizedBox(width: 4),
              Flexible(child: titleText),
            ],
          ),
          actions: [
            if (_narrow)
              IconButton(
                tooltip: words.calendars,
                icon: Badge(
                  isLabelVisible: widget.coming.unanswered.isNotEmpty,
                  child: const Icon(Icons.checklist),
                ),
                onPressed: () => _sheet(
                  context,
                  shape == Shape.month ? null : (first, last),
                ),
              ),
            if (roomy)
              SegmentedButton<Shape>(
                showSelectedIcon: false,
                segments: [
                  for (final shape in Shape.values)
                    ButtonSegment(value: shape, label: Text(name(shape))),
                ],
                selected: {shape},
                onSelectionChanged: (to) => _to(shape: to.single),
              )
            else
              PopupMenuButton<Shape>(
                tooltip: words.viewAs,
                initialValue: shape,
                icon: const Icon(Icons.view_week_outlined),
                onSelected: (to) => _to(shape: to),
                itemBuilder: (_) => [
                  for (final shape in Shape.values)
                    PopupMenuItem(value: shape, child: Text(name(shape))),
                ],
              ),
            const SizedBox(width: 8),
            if (roomy)
              FilledButton.icon(
                onPressed: _calendars.writable.isEmpty ? null : _new,
                icon: const Icon(Icons.add, size: 18),
                label: Text(words.newEvent),
              )
            else
              IconButton.filled(
                tooltip: words.newEvent,
                icon: const Icon(Icons.add),
                onPressed: _calendars.writable.isEmpty ? null : _new,
              ),
          ],
        );
      },
    );
  }

  /// The calendars, where there is no room for them beside the days.
  Future<void> _sheet(BuildContext context, (Day, Day)? shown) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => FractionallySizedBox(
          heightFactor: 0.85,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              _calendars,
              _calendars.names,
              widget.coming,
            ]),
            builder: (context, _) =>
                _side(shown, then: () => Navigator.pop(context)),
          ),
        ),
      );

  /// What the person is to know now: what begins, and what went wrong.
  Widget _band(BuildContext context) {
    final words = CalendarStrings.of(context);
    final wab = WabColors.of(context);
    Widget line(Widget text, List<Widget> actions) => Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: wab.lineColor)),
        ),
        child: Row(
          children: [
            Expanded(child: text),
            ...actions,
          ],
        ),
      ),
    );
    final sheet = _sheetNow;
    final trouble =
        _calendars.trouble ?? (sheet?.times == null ? null : sheet?.trouble);
    return Column(
      children: [
        for (final time in widget.coming.reminded)
          line(
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: titleOf(words, time),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text:
                        '  ${words.startsIn(time, _calendars.now(), _calendars.today)}'
                        '${time.brief!.place.isEmpty ? '' : '  ${time.brief!.place}'}',
                  ),
                ],
              ),
            ),
            [
              TextButton(onPressed: () => _open(time), child: Text(words.open)),
              TextButton(
                onPressed: () => widget.coming.dismiss(time),
                child: Text(words.dismiss),
              ),
            ],
          ),
        if (trouble != null && _calendars.loaded)
          line(
            Text(words.why(trouble), style: TextStyle(color: wab.sealInkColor)),
            [
              TextButton(
                onPressed: _calendars.again,
                child: Text(words.tryAgain),
              ),
            ],
          ),
      ],
    );
  }

  /// The days that are shown, as they were read.
  Sheet? _sheetNow;

  /// [TimeView.key] of the one that is open, which an address may name without
  /// a date.
  String? _keyOf(AtEvent open) {
    for (final time in _sheetNow?.times ?? const <TimeView>[]) {
      if (time.brief case final what?
          when what.calendar == open.calendar &&
              what.event == open.event &&
              (open.on == null || open.on == what.date)) {
        return time.key;
      }
    }
    return null;
  }

  Widget _days(
    BuildContext context,
    Shape shape,
    Day first,
    Day last,
    String? chosen,
  ) {
    final words = CalendarStrings.of(context);
    final sheet = _sheetNow!;
    final times = sheet.times;
    if (times == null) {
      final trouble =
          _calendars.trouble ?? (_calendars.loaded ? sheet.trouble : null);
      return trouble == null
          ? const Center(child: CircularProgressIndicator())
          : NotRead(
              words.why(trouble),
              tryAgain: words.tryAgain,
              again: _calendars.again,
            );
    }
    Color hue(TimeView time) => hueOf(_calendars, time.on);
    final now = _calendars.now();
    return switch (shape) {
      Shape.day || Shape.week => Hours(
        key: ValueKey(shape),
        days: [for (var d = first; !(d > last); d = d.plus(1)) d],
        times: times,
        now: now,
        hue: hue,
        chosen: chosen,
        onOpen: _open,
        onNew: (start, {end, allDay = false}) =>
            _new(start: start, end: end, allDay: allDay),
        onDay: (day) => _to(shape: Shape.day, day: day),
        onMoved: _moved,
      ),
      Shape.month => Weeks(
        month: _day,
        times: times,
        today: Day.of(now),
        hue: hue,
        chosen: chosen,
        onOpen: _open,
        onNew: (day) => _new(start: Wall(day, 9 * 60)),
        onDay: (day) => _to(shape: Shape.day, day: day),
      ),
      Shape.list => Agenda(
        first: first,
        days: Shape.listed,
        times: times,
        now: now,
        hue: hue,
        chosen: chosen,
        onOpen: _open,
        onDay: (day) => _to(shape: Shape.day, day: day),
      ),
    };
  }
}

/// What the notices say, in [words].
Telling tellingOf(CalendarStrings words, Calendars calendars) => (
  reminder: (time) => Notice(
    id: time.key,
    title: titleOf(words, time),
    body: [
      words.startsIn(time, calendars.now(), calendars.today),
      if (time.brief!.place.isNotEmpty) time.brief!.place,
    ].join('  '),
    place: placeOf(time.brief!.calendar, time.brief!.event, time.brief!.date),
  ),
  invitation: (time, by) => Notice(
    id: 'invited/${time.brief!.calendar}/${time.brief!.event}',
    title: words.invites(by),
    body: '${titleOf(words, time)}  ${words.when(time, calendars.today)}',
    place: placeOf(time.brief!.calendar, time.brief!.event, time.brief!.date),
  ),
);

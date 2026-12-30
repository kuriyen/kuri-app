// Making an event, and changing one.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'calendars.dart';
import 'day.dart';
import 'free.dart';
import 'month_grid.dart';
import 'parts.dart';
import 'repeat_form.dart';
import 'rooms.dart';
import 'strings.dart';
import 'when.dart';

/// What to begin with.
typedef Beginning = ({What what, List<String> guests, String? calendar});

/// An event as it was made or changed, and whether its rooms are asked for that:
/// about [on] alone, if only that time of it was changed.
typedef Written = ({EventView event, bool asks, Day? on});

/// Makes an event that is [from] at first; the event, once it is made.
Future<Written?> makeEvent(
  BuildContext context, {
  required Calendars calendars,
  required Who who,
  required Beginning from,
  Rooms? rooms,
  FindTime? findTime,
}) => _open(
  context,
  (narrow) => _EventForm(
    calendars: calendars,
    who: who,
    from: from,
    rooms: rooms,
    findTime: findTime,
    narrow: narrow,
  ),
);

/// Changes [event], which is looked at as it is on [on].
Future<Written?> changeEvent(
  BuildContext context, {
  required Calendars calendars,
  required Who who,
  required EventView event,
  required Day on,
  Rooms? rooms,
  FindTime? findTime,
}) => _open(
  context,
  (narrow) => _EventForm(
    calendars: calendars,
    who: who,
    from: (
      what: event.what,
      guests: event.event.guests,
      calendar: event.calendar,
    ),
    seen: event,
    on: on,
    rooms: rooms,
    findTime: findTime,
    narrow: narrow,
  ),
);

Future<Written?> _open(
  BuildContext context,
  Widget Function(bool narrow) form,
) {
  final narrow = MediaQuery.sizeOf(context).width < narrowWidth;
  return showDialog<Written>(
    context: context,
    barrierDismissible: false,
    builder: (_) => narrow
        ? Dialog.fullscreen(child: form(true))
        : Dialog(child: SizedBox(width: 620, child: form(false))),
  );
}

/// The zones that are offered; any other is written by its name.
const _zones = [
  'Asia/Shanghai',
  'Asia/Hong_Kong',
  'Asia/Taipei',
  'Asia/Tokyo',
  'Asia/Seoul',
  'Asia/Singapore',
  'Asia/Kolkata',
  'Asia/Dubai',
  'Europe/London',
  'Europe/Paris',
  'Europe/Berlin',
  'Europe/Moscow',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Sao_Paulo',
  'Australia/Sydney',
  'Pacific/Auckland',
  'UTC',
];

/// In minutes before it begins; and before the midnight a whole day begins at.
const _before = [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];
const _beforeDays = [0, 360, 900, 2340, 9540];
const defaultReminder = 15;
const _defaultDayReminder = 900;

class _EventForm extends StatefulWidget {
  const _EventForm({
    required this.calendars,
    required this.who,
    required this.from,
    required this.narrow,
    this.seen,
    this.on,
    this.rooms,
    this.findTime,
  });

  final Calendars calendars;
  final Who who;
  final Beginning from;
  final EventView? seen;
  final Day? on;
  final Rooms? rooms;
  final FindTime? findTime;
  final bool narrow;

  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<_EventForm> {
  Calendars get _calendars => widget.calendars;

  /// The event as it was last read, and as the person first saw it here.
  late EventView? _seen = widget.seen;
  late final What _was = widget.from.what;
  late final Repeat? _repeatWas = widget.seen?.event.repeat;

  late final _title = TextEditingController(text: _was.title);
  late final _place = TextEditingController(text: _was.place);
  late final _notes = TextEditingController(text: _was.notes);
  late String? _calendar =
      widget.from.calendar ??
      _calendars.own?.id ??
      _calendars.writable.firstOrNull?.id;

  late bool _allDay = _was.when is Whole;
  late Wall _start;
  late Wall _end;
  late String _zone;

  /// How it repeats, as it was said for one that begins on [_ruleOf], and
  /// whether the person said it. Its days go along with the beginning.
  late Repeat? _rule = _repeatWas;
  late Day _ruleOf = _was.when.first;
  bool _ruled = false;
  Repeat? get _repeat =>
      _start.day == _ruleOf ? _rule : _rule?.moved(_ruleOf, _start.day);

  void _repeats(Repeat? rule) {
    _rule = rule;
    _ruleOf = _start.day;
    _ruled = true;
  }

  /// They made it repeat otherwise, and did not only move it.
  bool get _repeatsNew => _ruled && _repeat != _repeatWas;
  late List<String> _guests = [...widget.from.guests];
  late List<int> _remind = [..._was.remind];
  late bool _private = _was.private;
  late bool _free = _was.free;

  /// The end is on the day after the beginning because of its time alone.
  late bool _nextDay = _isNextDay;
  bool get _isNextDay => _late(_end.minute) && _end.day == _start.day.plus(1);

  /// Late in the evening an end before the beginning is the next day's.
  bool _late(int end) => _start.minute >= 18 * 60 && end < _start.minute;

  bool _badStart = false;
  bool _badEnd = false;
  bool _saving = false;
  String? _says;

  /// What was sent last, under which name: the same sent again is done once.
  String? _sent;
  String _id = '';

  @override
  void initState() {
    super.initState();
    switch (_was.when) {
      case Timed(:final start, :final end, :final zone):
        _start = start;
        _end = end;
        _zone = zone;
      case Whole(:final first, :final last):
        _start = Wall(first, 9 * 60);
        _end = Wall(last, 9 * 60 + 30);
        _zone = _calendars.host.zone;
    }
    if (_was.when case Timed(
      :final start,
      :final end,
      :final zone,
    ) when widget.seen != null) {
      if (zone == _calendars.host.zone) {
        _wasHere = (localOf(start), localOf(end));
      } else {
        unawaited(_readHere(widget.seen!));
      }
    }
    for (final text in [_title, _place, _notes]) {
      text.addListener(_wrote);
    }
    _calendars.addListener(_heard);
  }

  /// One of the calendars may be gone, or called something else.
  void _heard() => setState(() {});

  /// When it was, on the clocks here: nobody is busy then because of it.
  (DateTime, DateTime)? _wasHere;

  Future<void> _readHere(EventView seen) async {
    try {
      final time = await _calendars.timeOf(seen);
      if (time == null || !mounted) return;
      setState(() => _wasHere = (time.start, time.end));
    } on BackendError {
      // Its own guests seem busy with it, then.
    }
  }

  @override
  void dispose() {
    _calendars
      ..removeListener(_heard)
      ..writing = false;
    _title.dispose();
    _place.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _wrote() => setState(() => _calendars.writing = _dirty);

  void _set(void Function() what) {
    setState(() {
      what();
      _says = null;
    });
    _calendars.writing = _dirty;
  }

  What get _now => What(
    when: _allDay ? Whole(_start.day, _end.day) : Timed(_start, _end, _zone),
    title: _title.text.trim(),
    place: _place.text.trim(),
    notes: _notes.text.trim() == _was.notes.trim()
        ? _was.notes
        : _notes.text.trim(),
    private: _private,
    free: _free,
    remind: _remind,
  );

  bool get _othersChanged =>
      _guests.join('\n') != widget.from.guests.join('\n');

  bool get _dirty => _now != _was || _repeatsNew || _othersChanged;

  bool get _backwards =>
      _allDay ? _end.day < _start.day : _end.compareTo(_start) <= 0;

  bool get _ready =>
      !_saving &&
      !_backwards &&
      (_allDay || !_badStart && !_badEnd) &&
      (widget.seen != null ||
          _calendars.writable.any((c) => c.id == _calendar));

  /// The end goes along with the beginning.
  void _begin(Wall to) => _set(() {
    final end = _end.plus(to.since(_start));
    // The fields show another time than what was written in them, then.
    if (to.minute != _start.minute) _badStart = false;
    if (end.minute != _end.minute) _badEnd = false;
    _end = end;
    _start = to;
    _nextDay = _isNextDay;
  });

  /// While it is written, too: the 2 of 21:00 is two in the night.
  void _endAt(int minute) {
    final day = _nextDay ? _end.day.plus(-1) : _end.day;
    _nextDay = day == _start.day && _late(minute);
    _end = Wall(_nextDay ? day.plus(1) : day, minute);
  }

  /// The event as it is written, if it is not there yet.
  Plan get _made {
    final now = _now;
    var when = now.when;
    if (_repeat case final repeat?) {
      final first = repeat.dates(when.first).firstOrNull;
      if (first != null) when = when.plusDays(first.since(when.first));
    }
    return Plan(
      now.copy(when: when),
      repeat: _repeat,
      guests: _guests,
    );
  }

  /// What [seen] becomes at [scope], by what is written.
  Plan _changed(EventView seen, Scope scope, Day on) => eventOf(
    seen,
    _was,
    _now,
    scope: scope,
    on: on,
    repeat: _repeatsNew ? _repeat : null,
    once: _rule == null && _repeatWas != null,
    guests: _othersChanged ? _guests : null,
  );

  /// When rooms are to be had: for one that repeats, from the time on that is
  /// looked at. Which times are meant is not said before it is saved.
  Meeting get _meeting {
    final seen = _seen;
    final Plan plan;
    if (seen == null) {
      plan = _made;
    } else {
      final on = widget.on ?? _was.when.first;
      final first = !seen.repeats || on == seen.event.what.when.first;
      plan = _changed(seen, first ? Scope.all : Scope.from, on);
    }
    return (
      when: plan.what.when.written,
      repeat: plan.repeat?.written,
      event: seen == null ? null : (calendar: seen.calendar, event: seen.id),
    );
  }

  Future<void> _save() async {
    if (!_ready) return;
    final words = CalendarStrings.of(context);
    final seen = _seen;
    final now = _now;
    final navigator = Navigator.of(context);
    var scope = Scope.all;
    final on = widget.on ?? _was.when.first;
    if (seen != null && seen.repeats) {
      final first = on == seen.event.what.when.first;
      // Who comes and how it repeats is not said of one time alone.
      final whole = _repeatsNew || _othersChanged;
      final asked = await askScope(
        context,
        words.whichTimes,
        among: [if (!whole) Scope.one, if (!first) Scope.from, Scope.all],
      );
      if (asked == null || !mounted) return;
      scope = asked;
    }
    setState(() {
      _saving = true;
      _says = null;
    });
    final asks =
        seen == null ||
        now.when != _was.when ||
        _repeatsNew ||
        _guests.any((d) => _isRoom(d) && !widget.from.guests.contains(d));
    String idFor(Object? what) {
      final text = jsonEncode([_calendar, seen?.version, scope.name, what]);
      if (_sent != text) {
        _sent = text;
        _id = newId();
      }
      return _id;
    }

    try {
      final EventView? done;
      if (seen == null) {
        final event = _made;
        done = await _calendars.add(
          _calendar!,
          event,
          id: idFor(event.written),
        );
      } else {
        final event = _changed(seen, scope, on);
        done = await _calendars.change(
          seen,
          event,
          id: idFor(event.written),
          scope: scope,
          on: on,
        );
      }
      _calendars.writing = false;
      navigator.pop(
        done == null
            ? null
            : (
                event: done,
                asks: asks,
                on: seen != null && seen.repeats && scope == Scope.one
                    ? on
                    : null,
              ),
      );
    } on BackendError catch (e) {
      if (!mounted) return;
      if (e.code == 'changed' && seen != null) {
        await _again(seen);
      } else {
        setState(
          () => _says =
              e.code == 'bad_time' && (e.message ?? '').contains('time zone')
              ? words.noZone
              : words.why(e),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Someone else changed it: what is written here goes on top of that.
  Future<void> _again(EventView seen) async {
    final words = CalendarStrings.of(context);
    try {
      final now = await _calendars.client.get(
        seen.calendar,
        seen.id,
        on: seen.on,
      );
      if (!mounted) return;
      setState(() {
        _seen = now;
        _says = words.changedSince;
      });
    } on BackendError catch (e) {
      if (mounted) setState(() => _says = words.why(e));
    }
  }

  Future<void> _leave() async {
    final words = CalendarStrings.of(context);
    if (_dirty) {
      final sure = await askSure(
        context,
        title: words.loseIt,
        text: words.loseItWhy,
        no: words.stay,
        yes: words.leave,
      );
      if (!sure || !mounted) return;
    }
    _calendars.writing = false;
    if (mounted) Navigator.pop(context);
  }

  bool _isRoom(String dot) => widget.rooms?.has(dot) ?? false;

  /// The event, if it is there already.
  ({String calendar, String event})? get _itself => switch (widget.seen) {
    null => null,
    final seen => (calendar: seen.calendar, event: seen.id),
  };

  /// The rooms among the guests, whom the shell shows; people are the page's.
  Widget _chooseRooms(BuildContext context, Rooms rooms) {
    final chosen = [
      for (final dot in _guests)
        if (rooms.has(dot)) dot,
    ];
    final timely = !_backwards && (_allDay || !_badStart && !_badEnd);
    return rooms.choosing(
      context,
      meeting: timely ? _meeting : null,
      chosen: chosen,
      most: maxGuests - _guests.length + chosen.length,
      // Whoever stays keeps their place: else it is not as it was.
      onChosen: (now) => _set(
        () => _guests = [
          for (final dot in _guests)
            if (!rooms.has(dot) || now.contains(dot)) dot,
          for (final dot in now)
            if (!_guests.contains(dot)) dot,
        ],
      ),
    );
  }

  Future<void> _invite() async {
    final words = CalendarStrings.of(context);
    final calendar = _calendars[_calendar ?? ''];
    final dots = await pickPeople(
      context,
      who: widget.who,
      names: _calendars.names,
      title: words.invite,
      without: {
        ..._guests,
        if (calendar != null) calendar.owner,
        ?_calendars.names.me?.id,
      },
    );
    if (dots == null || !mounted) return;
    _set(() => _guests = [..._guests, for (final d in dots) d.id]);
  }

  Future<void> _otherZone() async {
    final words = CalendarStrings.of(context);
    final zone = await askText(
      context,
      title: words.otherZone,
      yes: words.save,
      text: _zone,
      most: 64,
    );
    if (zone != null && mounted) _set(() => _zone = zone);
  }

  Widget _row(IconData icon, Widget child) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Icon(icon, size: 20, color: WabColors.of(context).mutedColor),
        ),
        const SizedBox(width: 12),
        // No wider than it is: a menu opens at the end of what opens it.
        Expanded(
          child: Align(alignment: AlignmentDirectional.topStart, child: child),
        ),
      ],
    ),
  );

  Widget _day(String label, Day day, ValueChanged<Day> onDay) {
    final words = CalendarStrings.of(context);
    return Semantics(
      label: label,
      child: OutlinedButton(
        onPressed: () async {
          final to = await askDay(
            context,
            chosen: day,
            today: _calendars.today,
          );
          if (to != null && mounted) onDay(to);
        },
        child: Text(words.longDay(day, _calendars.today)),
      ),
    );
  }

  Widget _moment(
    String label,
    Wall at,
    ValueChanged<Day> onDay,
    ValueChanged<int?> onMinute,
  ) => Row(
    children: [
      SizedBox(
        width: 48 * MediaQuery.textScalerOf(context).scale(1),
        child: Text(label, style: small(context)),
      ),
      Flexible(child: _day(label, at.day, onDay)),
      if (!_allDay) ...[
        const SizedBox(width: 8),
        TimeField(label: label, minute: at.minute, onMinute: onMinute),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final wab = WabColors.of(context);
    final today = _calendars.today;
    final here = _calendars.host.zone;
    final calendar = _calendars[_calendar ?? ''];
    final writable = _calendars.writable;
    final presets = <Repeat>[
      const Repeat(Every.day),
      if (_start.day.weekday < 6)
        const Repeat(Every.week, weekdays: [1, 2, 3, 4, 5]),
      Repeat(Every.week, weekdays: [_start.day.weekday]),
      const Repeat(Every.month),
      const Repeat(Every.year),
    ];
    final said = _allDay ? _beforeDays : _before;
    String before(int n) => _allDay ? words.beforeDay(n) : words.before(n);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _leave();
      },
      child: Column(
        mainAxisSize: widget.narrow ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Bar(
            title: Text(
              widget.seen == null ? words.newEvent : words.changeEvent,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            back: _leave,
            backTo: words.close,
            actions: [
              FilledButton(
                onPressed: _ready ? _save : null,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(words.save),
              ),
              const SizedBox(width: 8),
            ],
          ),
          if (_says case final says?)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(says, style: TextStyle(color: wab.sealInkColor)),
              ),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _title,
                    autofocus: widget.seen == null,
                    inputFormatters: [AtMost(maxTitle)],
                    style: Theme.of(context).textTheme.titleMedium,
                    onSubmitted: (_) => _save(),
                    decoration: InputDecoration(
                      labelText: words.title,
                      hintText: words.addTitle,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _row(
                    Icons.schedule,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _moment(
                          words.starts,
                          _start,
                          (day) => _begin(Wall(day, _start.minute)),
                          (minute) {
                            if (minute == null) {
                              _set(() => _badStart = true);
                            } else {
                              _badStart = false;
                              _begin(Wall(_start.day, minute));
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        _moment(
                          words.ends,
                          _end,
                          (day) => _set(() {
                            _end = Wall(day, _end.minute);
                            _nextDay = false;
                          }),
                          (minute) => _set(() {
                            _badEnd = minute == null;
                            if (minute != null) _endAt(minute);
                          }),
                        ),
                        if (_backwards || !_allDay && (_badStart || _badEnd))
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              !_allDay && (_badStart || _badEnd)
                                  ? words.noTime
                                  : words.endsBefore,
                              style: small(
                                context,
                              ).copyWith(color: wab.sealInkColor),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 16,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Check(
                              text: words.allDay,
                              value: _allDay,
                              onChanged: (on) => _set(() {
                                _allDay = on;
                                // The fields of the times are drawn anew.
                                _badStart = _badEnd = false;
                                // The reminders of one mean nothing for the
                                // other.
                                if (_remind.isNotEmpty) {
                                  _remind = [
                                    on ? _defaultDayReminder : defaultReminder,
                                  ];
                                }
                                if (!on && _end.compareTo(_start) <= 0) {
                                  _end = _start.plus(30);
                                }
                              }),
                            ),
                            if (!_allDay)
                              PopupMenuButton<String>(
                                tooltip: words.zone,
                                onSelected: (zone) => zone.isEmpty
                                    ? _otherZone()
                                    : _set(() => _zone = zone),
                                itemBuilder: (_) => [
                                  for (final zone in {here, _zone, ..._zones})
                                    PopupMenuItem(
                                      value: zone,
                                      child: Text(
                                        zone == here
                                            ? '$zone (${words.zoneHere})'
                                            : zone,
                                      ),
                                    ),
                                  PopupMenuItem(
                                    value: '',
                                    child: Text(words.otherZone),
                                  ),
                                ],
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _zone,
                                        style: small(context).copyWith(
                                          color: _zone == here
                                              ? null
                                              : wab.sealInkColor,
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _row(
                    Icons.repeat,
                    PopupMenuButton<int>(
                      tooltip: words.repeats,
                      onSelected: (n) async {
                        if (n == -1) return _set(() => _repeats(null));
                        if (n < presets.length) {
                          return _set(() => _repeats(presets[n]));
                        }
                        final repeat = await askRepeat(
                          context,
                          from: _repeat,
                          first: _start.day,
                          today: today,
                        );
                        if (repeat != null && mounted) {
                          _set(() => _repeats(repeat));
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: -1, child: Text(words.never)),
                        for (final (n, repeat) in presets.indexed)
                          PopupMenuItem(
                            value: n,
                            child: Text(
                              words.repeat(repeat, _start.day, today),
                            ),
                          ),
                        PopupMenuItem(
                          value: presets.length,
                          child: Text(words.custom),
                        ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _repeat == null
                                    ? words.never
                                    : words.repeat(_repeat!, _start.day, today),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _row(Icons.group_outlined, _people(words, calendar)),
                  if (widget.rooms case final rooms?)
                    _row(
                      Icons.meeting_room_outlined,
                      _chooseRooms(context, rooms),
                    ),
                  _row(
                    Icons.place_outlined,
                    TextField(
                      controller: _place,
                      inputFormatters: [AtMost(maxPlace)],
                      decoration: InputDecoration(
                        labelText: words.place,
                        hintText: words.addPlace,
                      ),
                    ),
                  ),
                  _row(
                    Icons.notes,
                    TextField(
                      controller: _notes,
                      inputFormatters: [AtMost(maxNotes)],
                      minLines: 2,
                      maxLines: 8,
                      decoration: InputDecoration(
                        labelText: words.notes,
                        hintText: words.addNotes,
                      ),
                    ),
                  ),
                  _row(
                    Icons.notifications_none,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (n, minutes) in _remind.indexed)
                          Row(
                            children: [
                              DropdownButton<int>(
                                value: minutes,
                                onChanged: (to) => _set(() {
                                  _remind = {
                                    ..._remind.take(n),
                                    to!,
                                    ..._remind.skip(n + 1),
                                  }.toList();
                                }),
                                items: [
                                  for (final one in {
                                    ...said,
                                    minutes,
                                  }.toList()..sort())
                                    DropdownMenuItem(
                                      value: one,
                                      child: Text(before(one)),
                                    ),
                                ],
                              ),
                              IconButton(
                                tooltip: words.dropReminder,
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => _set(
                                  () => _remind = [..._remind]..removeAt(n),
                                ),
                              ),
                            ],
                          ),
                        if (_remind.length < maxReminders)
                          TextButton(
                            onPressed: () => _set(() {
                              final next = said.firstWhere(
                                (one) =>
                                    !_remind.contains(one) &&
                                    (_remind.isNotEmpty ||
                                        one ==
                                            (_allDay
                                                ? _defaultDayReminder
                                                : defaultReminder)),
                                orElse: () => 0,
                              );
                              _remind = {..._remind, next}.toList();
                            }),
                            child: Text(
                              _remind.isEmpty
                                  ? '${words.noReminder} · ${words.add}'
                                  : words.addReminder,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _row(
                    Icons.calendar_today_outlined,
                    widget.seen != null ||
                            writable.length < 2 &&
                                writable.every((c) => c.id == _calendar)
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              calendar == null
                                  ? ''
                                  : _calendars.nameOf(calendar),
                            ),
                          )
                        : DropdownButton<String>(
                            // It may be deleted, or shared no longer.
                            value: writable.any((c) => c.id == _calendar)
                                ? _calendar
                                : null,
                            isExpanded: true,
                            onChanged: (id) => _set(() {
                              _calendar = id;
                              // Its owner is not a guest there.
                              _guests = [
                                for (final dot in _guests)
                                  if (dot != _calendars[id!]?.owner) dot,
                              ];
                            }),
                            items: [
                              for (final c in writable)
                                DropdownMenuItem(
                                  value: c.id,
                                  child: Row(
                                    children: [
                                      Swatch(hueOf(_calendars, c.id)),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          _calendars.nameOf(c),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.only(left: 32),
                    title: Text(words.takesTime),
                    subtitle: Text(words.takesTimeWhy, style: small(context)),
                    value: !_free,
                    onChanged: (on) => _set(() => _free = !on),
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.only(left: 32),
                    title: Text(words.isPrivate),
                    subtitle: Text(words.isPrivateWhy, style: small(context)),
                    value: _private,
                    onChanged: (on) => _set(() => _private = on),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _people(CalendarStrings words, CalendarView? calendar) =>
      ListenableBuilder(
        listenable: _calendars.names,
        builder: (context, _) {
          final names = _calendars.names;
          final here = _zone == _calendars.host.zone;
          final people = [
            for (final dot in _guests)
              if (!_isRoom(dot)) dot,
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final dot in people)
                    InputChip(
                      backgroundColor: Colors.transparent,
                      avatar: Sign(dot: names[dot], size: 22),
                      label: Text(names.of(dot)),
                      deleteButtonTooltipMessage: words.uninvite(names.of(dot)),
                      onDeleted: () => _set(
                        () => _guests = [
                          for (final d in _guests)
                            if (d != dot) d,
                        ],
                      ),
                    ),
                  if (_guests.length < maxGuests)
                    TextButton.icon(
                      onPressed: _invite,
                      icon: const Icon(Icons.person_add_alt, size: 18),
                      label: Text(words.invite),
                    ),
                ],
              ),
              // The clocks elsewhere are not known here.
              if (people.isNotEmpty && !_allDay && here && !_backwards)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FreeList(
                    calendars: _calendars,
                    dots: [if (calendar != null) calendar.owner, ...people],
                    rooms: [
                      for (final dot in _guests)
                        if (_isRoom(dot)) dot,
                    ],
                    findTime: widget.findTime,
                    event: _itself,
                    start: _start,
                    end: _end,
                    but: _wasHere,
                    onTime: _begin,
                  ),
                ),
            ],
          );
        },
      );
}

class _Check extends StatelessWidget {
  const _Check({
    required this.text,
    required this.value,
    required this.onChanged,
  });

  final String text;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(value: value, onChanged: (on) => onChanged(on!)),
          Text(text),
          const SizedBox(width: 4),
        ],
      ),
    ),
  );
}

/// A time of the day, written or chosen.
class TimeField extends StatefulWidget {
  const TimeField({
    super.key,
    required this.label,
    required this.minute,
    required this.onMinute,
  });

  final String label;
  final int minute;

  /// Null while what is written is no time.
  final ValueChanged<int?> onMinute;

  @override
  State<TimeField> createState() => _TimeFieldState();
}

class _TimeFieldState extends State<TimeField> {
  late final _text = TextEditingController(text: clock(widget.minute));
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
      } else if (minuteOf(_text.text) != null) {
        _text.text = clock(widget.minute);
      }
    });
  }

  @override
  void didUpdateWidget(TimeField old) {
    super.didUpdateWidget(old);
    if (old.minute != widget.minute && minuteOf(_text.text) != widget.minute) {
      _text.text = clock(widget.minute);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 112 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.5),
    child: Semantics(
      label: widget.label,
      child: TextField(
        controller: _text,
        focusNode: _focus,
        keyboardType: TextInputType.datetime,
        onChanged: (text) => widget.onMinute(minuteOf(text)),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
          suffixIconConstraints: const BoxConstraints(maxWidth: 36),
          suffixIcon: PopupMenuButton<int>(
            tooltip: widget.label,
            padding: EdgeInsets.zero,
            initialValue: widget.minute ~/ 30 * 30,
            icon: const Icon(Icons.arrow_drop_down, size: 20),
            onSelected: (minute) {
              _text.text = clock(minute);
              widget.onMinute(minute);
            },
            itemBuilder: (_) => [
              for (var minute = 0; minute < minutesOfDay; minute += 30)
                PopupMenuItem(
                  value: minute,
                  height: 36,
                  child: Text(clock(minute)),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

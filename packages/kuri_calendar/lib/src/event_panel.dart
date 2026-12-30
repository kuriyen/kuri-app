// All of one event, at one time of it.

import 'dart:async';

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
import 'when.dart';

/// An event, as a shell is told of it: [people] are those who are to be there,
/// whoever organises it first.
typedef Meant = ({String calendar, String event, List<String> people});

/// What a shell puts with an event, under when and where it is; null for
/// nothing.
typedef WithEvent = Widget? Function(BuildContext context, Meant meant);

/// What of the guests of [event] are [rooms].
RoomsOf roomsOf(Rooms rooms, EventView event) => (
  calendar: event.calendar,
  event: event.id,
  on: event.on == null ? null : '${event.on}',
  answers: {
    for (final MapEntry(:key, :value) in event.guests.entries)
      if (rooms.has(key)) key: value,
  },
);

class EventPanel extends StatefulWidget {
  const EventPanel({
    super.key,
    required this.calendars,
    required this.calendar,
    required this.event,
    required this.on,
    required this.onClose,
    required this.onEdit,
    required this.onCopy,
    this.onFound,
    this.withEvent,
    this.rooms,
  });

  final Calendars calendars;
  final String calendar;
  final String event;

  /// The time of it that is looked at; its first, or all, without.
  final Day? on;
  final VoidCallback onClose;
  final Future<void> Function(EventView event, Day on) onEdit;
  final ValueChanged<EventView> onCopy;

  /// Told once of when it is.
  final ValueChanged<Day>? onFound;
  final WithEvent? withEvent;
  final Rooms? rooms;

  @override
  State<EventPanel> createState() => _EventPanelState();
}

class _EventPanelState extends State<EventPanel> {
  Calendars get _calendars => widget.calendars;

  EventView? _event;

  /// The time of it that is shown: one that was answered for alone, if none
  /// was asked for.
  late Day? _on = widget.on;

  /// When it is on the clocks here; not known for one set in another zone and
  /// on none of the calendars of the one here.
  TimeView? _time;
  BackendError? _trouble;
  bool _reading = false;
  bool _stale = false;
  bool _busy = false;
  late final StreamSubscription<void> _moved;

  @override
  void initState() {
    super.initState();
    _moved = _calendars.moved.listen((_) => _read());
    _read();
  }

  @override
  void dispose() {
    unawaited(_moved.cancel());
    super.dispose();
  }

  Future<void> _read() async {
    if (_reading) {
      _stale = true;
      return;
    }
    _reading = true;
    try {
      do {
        _stale = false;
        final event = await _calendars.client.get(
          widget.calendar,
          widget.event,
          on: _on,
        );
        final time = await _calendars.timeOf(event);
        if (!mounted) return;
        final first = _event == null;
        setState(() {
          _event = event;
          _time = time;
          _trouble = null;
        });
        if (first) {
          widget.onFound?.call(time?.spans.$1 ?? event.what.when.first);
        }
      } while (_stale);
    } on BackendError catch (e) {
      if (mounted) setState(() => _trouble = e);
    } finally {
      _reading = false;
    }
  }

  Future<void> _try(Future<void> Function() what) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await what();
    } on BackendError catch (e) {
      if (mounted) tellTrouble(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _answer(EventView e, Reply reply) async {
    final words = CalendarStrings.of(context);
    Day? on;
    if (e.repeats) {
      final scope = await askScope(
        context,
        words.whichAnswered,
        among: const [Scope.one, Scope.all],
      );
      if (scope == null || !mounted) return;
      if (scope == Scope.one) on = e.on ?? e.event.what.when.first;
    }
    await _try(() async {
      await _calendars.answer(e, reply, id: newId(), on: on);
      if (on == null || on == _on || !mounted) return;
      _on = on;
      unawaited(_read());
    });
  }

  Future<void> _delete(EventView e) async {
    final words = CalendarStrings.of(context);
    final on = e.on ?? e.event.what.when.first;
    var scope = Scope.all;
    if (e.repeats) {
      final first = on == e.event.what.when.first;
      final asked = await askScope(
        context,
        words.whichDeleted,
        among: [Scope.one, if (!first) Scope.from, Scope.all],
      );
      if (asked == null) return;
      scope = asked;
    } else {
      final sure = await askSure(
        context,
        title: words.delete,
        text: words.deleteAsk(_people(e).length),
        no: words.keep,
        yes: words.delete,
      );
      if (!sure) return;
    }
    if (!mounted) return;
    await _try(() async {
      await _calendars.cancel(e, id: newId(), scope: scope, on: on);
      if (mounted) widget.onClose();
    });
  }

  /// Who is invited, and what they answered: rooms are none of them.
  Map<String, Reply?> _people(EventView e) => {
    for (final MapEntry(:key, :value) in e.guests.entries)
      if (!(widget.rooms?.has(key) ?? false)) key: value,
  };

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final e = _event;
    return Column(
      children: [
        Bar(
          title: const SizedBox.shrink(),
          back: widget.onClose,
          backTo: words.close,
          actions: [
            if (e != null && _trouble?.code != 'not_found') ...[
              if (e.change)
                IconButton(
                  tooltip: words.edit,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _busy
                      ? null
                      : () => _try(
                          () =>
                              widget.onEdit(e, e.on ?? e.event.what.when.first),
                        ),
                ),
              IconButton(
                tooltip: words.copyOf,
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => widget.onCopy(e),
              ),
              if (e.change)
                IconButton(
                  tooltip: words.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : () => _delete(e),
                ),
            ],
          ],
        ),
        Expanded(
          child: switch ((_trouble, e)) {
            (BackendError(code: 'not_found'), _) => Empty(
              icon: Icons.event_busy_outlined,
              title: words.gone,
              body: words.goneWhy,
            ),
            (final trouble?, null) => NotRead(
              words.why(trouble),
              tryAgain: words.tryAgain,
              again: _read,
            ),
            (_, null) => const Center(child: CircularProgressIndicator()),
            (final trouble, final e?) => Column(
              children: [
                if (trouble != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            words.why(trouble),
                            style: small(context),
                          ),
                        ),
                        TextButton(
                          onPressed: _read,
                          child: Text(words.tryAgain),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([
                      _calendars,
                      _calendars.names,
                    ]),
                    builder: (context, _) => _all(context, words, e),
                  ),
                ),
              ],
            ),
          },
        ),
      ],
    );
  }

  Widget _all(BuildContext context, CalendarStrings words, EventView e) {
    final wab = WabColors.of(context);
    final names = _calendars.names;
    final today = _calendars.today;
    final what = e.what;
    final time = _time;
    final away = switch (what.when) {
      Timed(:final zone) => zone != _calendars.host.zone,
      Whole() => false,
    };
    final asSet = words.whenOf(what.when, today);
    final me = names.me?.id;
    final invited = e.guests.containsKey(me);
    final mine = e.guests[me];
    final calendar = _calendars[time?.on ?? e.calendar];
    final organiser = names.of(e.organiser);

    Widget row(IconData icon, String label, Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: label,
            child: Icon(icon, size: 20, color: wab.mutedColor),
          ),
          const SizedBox(width: 12),
          Expanded(child: child),
        ],
      ),
    );

    final guests = _people(e);
    int count(Reply? r) => guests.values.where((g) => g == r).length;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Swatch(hueOf(_calendars, time?.on ?? e.calendar)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SelectableText(
                      what.title.isEmpty ? words.untitled : what.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              row(
                Icons.schedule,
                words.time,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!away)
                      Text(asSet)
                    else ...[
                      if (time != null) Text(words.when(time, today)),
                      Text(
                        words.inZone(asSet, (what.when as Timed).zone),
                        style: time == null ? null : small(context),
                      ),
                      if (time?.guess ?? false)
                        Text(words.zoneGuessed, style: small(context)),
                    ],
                    if (e.event.repeat case final repeat?)
                      Text(
                        words.repeat(repeat, e.event.what.when.first, today),
                        style: small(context),
                      ),
                    if (e.on != null && e.apart.contains(e.on))
                      Text(words.apartNote, style: small(context)),
                  ],
                ),
              ),
              if (what.place.isNotEmpty)
                row(
                  Icons.place_outlined,
                  words.place,
                  LinkedText(what.place, open: _calendars.host.openLink),
                ),
              if (widget.withEvent?.call(context, (
                    calendar: e.calendar,
                    event: e.id,
                    people: [
                      e.organiser,
                      for (final dot in guests.keys)
                        if (dot != e.organiser) dot,
                    ],
                  ))
                  case final its?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 32,
                    top: 4,
                    bottom: 4,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: its,
                  ),
                ),
              row(
                Icons.person_outline,
                words.organiser,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Someone(
                      dot: e.organiser,
                      child: Text(
                        e.organiser == me
                            ? '$organiser (${words.you})'
                            : organiser,
                      ),
                    ),
                    Text(words.organiser, style: small(context)),
                    if (e.left)
                      Text(
                        words.organiserLeft,
                        style: small(context).copyWith(color: wab.sealInkColor),
                      ),
                  ],
                ),
              ),
              if (widget.rooms case final rooms?
                  when guests.length < e.guests.length)
                row(
                  Icons.meeting_room_outlined,
                  words.rooms,
                  rooms.withEvent(context, roomsOf(rooms, e)),
                ),
              if (guests.isNotEmpty)
                row(
                  Icons.group_outlined,
                  words.guests(guests.length),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(words.guests(guests.length)),
                      Text(
                        words.answers(
                          yes: count(Reply.yes),
                          no: count(Reply.no),
                          maybe: count(Reply.maybe),
                          none: count(null),
                        ),
                        style: small(context),
                      ),
                      const SizedBox(height: 4),
                      for (final MapEntry(key: dot, value: reply)
                          in guests.entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Someone(
                                dot: dot,
                                sign: true,
                                child: Sign(dot: names[dot], size: 24),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Someone(
                                    dot: dot,
                                    child: Text(
                                      dot == me
                                          ? '${names.of(dot)} (${words.you})'
                                          : names.of(dot),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(words.replied(reply), style: small(context)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              if (what.notes.isNotEmpty)
                row(
                  Icons.notes,
                  words.notes,
                  LinkedText(what.notes, open: _calendars.host.openLink),
                ),
              if (what.remind.isNotEmpty)
                row(
                  Icons.notifications_none,
                  words.reminder,
                  Text(
                    [
                      for (final n in what.remind)
                        what.when is Whole
                            ? words.beforeDay(n)
                            : words.before(n),
                    ].join('\n'),
                  ),
                ),
              if (what.private || what.free)
                row(
                  what.private ? Icons.lock_outline : Icons.event_available,
                  what.private ? words.private : words.isFree,
                  Text(
                    [
                      if (what.private) words.private,
                      if (what.free) words.isFree,
                    ].join(' · '),
                  ),
                ),
              if (calendar != null)
                row(
                  Icons.calendar_today_outlined,
                  words.onCalendar,
                  Text(_calendars.nameOf(calendar)),
                ),
            ],
          ),
        ),
        if (invited)
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: wab.lineColor)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(words.willYou, style: small(context)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final reply in const [
                      Reply.yes,
                      Reply.no,
                      Reply.maybe,
                    ])
                      Semantics(
                        selected: mine == reply,
                        child: mine == reply
                            ? FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _answer(e, reply),
                                icon: const Icon(Icons.check, size: 18),
                                label: Text(words.reply(reply)),
                              )
                            : OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => _answer(e, reply),
                                child: Text(words.reply(reply)),
                              ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

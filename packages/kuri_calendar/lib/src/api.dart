// The home's calendars as their service tells of them: kuri-dot's contract
// (calendar/src/api.rs, calendar/src/entry.rs), its answers read into the
// types here, and its refusals as they come, each a BackendError.

import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:kuri_shell/kuri_shell.dart';

import 'day.dart';
import 'when.dart';

/// The contract of the calendars' service.
const calendarContract = 'calendar/1';

/// The longest texts, in characters, and the most of the rest.
const maxTitle = 200;
const maxPlace = 500;
const maxNotes = 8000;
const maxName = 100;
const maxGuests = 500;
const maxReminders = 5;

/// The most calendars asked of at once, and the most people.
const maxAsked = 200;
const maxDots = 50;

typedef _Said = Map<Object?, Object?>;

BackendError _bad(String what) =>
    BackendError('bad_answer', message: 'calendar said $what');

/// What `key` of `said` holds. A test and not a cast: the web drops casts.
T _need<T>(_Said said, String key) => switch (said[key]) {
  final T value => value,
  final other => throw _bad('$key as ${other.runtimeType}'),
};

/// One that is left out where it is empty.
T _or<T>(_Said said, String key, T none) =>
    said[key] == null ? none : _need(said, key);

_Said _map(Object? said) =>
    said is _Said ? said : throw _bad('${said.runtimeType} for a map');

String _text(Object? said) =>
    said is String ? said : throw _bad('${said.runtimeType} for a text');

int _number(Object? said) =>
    said is int ? said : throw _bad('${said.runtimeType} for a number');

List<T> _all<T>(_Said said, String key, T Function(Object? item) read) => [
  for (final item in _or<List<Object?>>(said, key, const [])) read(item),
];

DateTime _time(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

/// Reads what is written in letters: a date, a time, a way to repeat.
T _read<T>(T Function() read) {
  try {
    return read();
  } on FormatException catch (e) {
    throw _bad('$e');
  }
}

Day _day(Object? said) => _read(() => Day.parse(_text(said)));

When _when(_Said said) => _read(() => When.read(_map(said['when'])));

/// What one may do with a calendar, each with all before it.
enum Level {
  /// See when something is on it, and not what.
  busy,

  /// See what is on it, but for what is private.
  read,

  /// Change what is on it, and see what is private.
  write,

  /// Name it and share it.
  manage;

  bool operator >=(Level other) => index >= other.index;

  static Level _of(Object? said) => values.asNameMap()[said] ?? busy;
}

enum Reply {
  yes,
  no,
  maybe;

  static Reply? _of(Object? said) => values.asNameMap()[said];
}

/// The calendar that is [dot]'s own.
String ownOf(String dot) => 'own_$dot';

final class CalendarView {
  const CalendarView({
    required this.id,
    required this.name,
    required this.owner,
    required this.level,
    this.sharing,
  });

  factory CalendarView.read(Object? said) {
    final map = _map(said);
    return CalendarView(
      id: _need(map, 'id'),
      name: _need(map, 'name'),
      owner: _need(map, 'owner'),
      level: Level._of(map['level']),
      sharing: map['shared'] == null ? null : Sharing._read(map['shared']),
    );
  }

  final String id;

  /// None for someone's own, which is called after them.
  final String? name;
  final String owner;

  /// What the one here may do with it.
  final Level level;

  /// Only of one that was looked at, by someone who may change it.
  final Sharing? sharing;

  bool get isOwn => id == ownOf(owner);
}

final class Sharing {
  const Sharing({this.everyone, this.dots = const {}});

  factory Sharing._read(Object? said) {
    final map = _map(said);
    return Sharing(
      everyone: map['everyone'] == null ? null : Level._of(map['everyone']),
      dots: {
        for (final one in _all(map, 'dots', _map))
          _need<String>(one, 'dot'): Level._of(one['level']),
      },
    );
  }

  /// What everyone may do whom its owner can reach; none for nothing.
  final Level? everyone;
  final Map<String, Level> dots;
}

/// What an event is at one time of it.
final class What {
  const What({
    required this.when,
    this.title = '',
    this.place = '',
    this.notes = '',
    this.private = false,
    this.free = false,
    this.remind = const [],
  });

  factory What._read(Object? said) {
    final map = _map(said);
    return What(
      when: _when(map),
      title: _or(map, 'title', ''),
      place: _or(map, 'place', ''),
      notes: _or(map, 'notes', ''),
      private: _or(map, 'private', false),
      free: _or(map, 'free', false),
      remind: _all(map, 'remind', _number),
    );
  }

  final When when;
  final String title;
  final String place;
  final String notes;

  /// Those who may only read the calendar see that something is on, and not
  /// what.
  final bool private;

  /// It takes up nobody's time.
  final bool free;

  /// In minutes before it begins.
  final List<int> remind;

  What copy({
    When? when,
    String? title,
    String? place,
    String? notes,
    bool? private,
    bool? free,
    List<int>? remind,
  }) => What(
    when: when ?? this.when,
    title: title ?? this.title,
    place: place ?? this.place,
    notes: notes ?? this.notes,
    private: private ?? this.private,
    free: free ?? this.free,
    remind: remind ?? this.remind,
  );

  Map<String, Object?> get written => {
    'when': when.written,
    if (title.isNotEmpty) 'title': title,
    if (place.isNotEmpty) 'place': place,
    if (notes.isNotEmpty) 'notes': notes,
    if (private) 'private': true,
    if (free) 'free': true,
    if (remind.isNotEmpty) 'remind': [...remind],
  };

  @override
  bool operator ==(Object other) =>
      other is What &&
      other.when == when &&
      other.title == title &&
      other.place == place &&
      other.notes == notes &&
      other.private == private &&
      other.free == free &&
      listEquals(other.remind, remind);

  @override
  int get hashCode => Object.hash(
    when,
    title,
    place,
    notes,
    private,
    free,
    Object.hashAll(remind),
  );
}

/// An event with all its times: [what] is the first.
final class Plan {
  const Plan(this.what, {this.repeat, this.guests = const []});

  factory Plan._read(Object? said) {
    final map = _map(said);
    return Plan(
      What._read(map['what']),
      repeat: map['repeat'] == null
          ? null
          : _read(() => Repeat.read(_map(map['repeat']))),
      guests: _all(map, 'guests', _text),
    );
  }

  final What what;
  final Repeat? repeat;

  /// The dots that are invited.
  final List<String> guests;

  Map<String, Object?> get written => {
    'what': what.written,
    if (repeat != null) 'repeat': repeat!.written,
    if (guests.isNotEmpty) 'guests': [...guests],
  };
}

final class EventView {
  const EventView({
    required this.calendar,
    required this.id,
    required this.version,
    required this.event,
    required this.organiser,
    this.on,
    this.oneWhat,
    this.apart = const [],
    this.guests = const {},
    this.left = false,
    this.change = false,
  });

  factory EventView.read(Object? said) {
    final map = _map(said);
    final on = map['on'] == null ? null : _map(map['on']);
    return EventView(
      calendar: _need(map, 'calendar'),
      id: _need(map, 'id'),
      version: _need(map, 'version'),
      event: Plan._read(map['event']),
      organiser: _need(map, 'organiser'),
      on: on == null ? null : _day(on['date']),
      oneWhat: on == null ? null : What._read(on['what']),
      apart: _all(map, 'apart', _day),
      guests: {
        for (final guest in _all(map, 'guests', _map))
          _need<String>(guest, 'dot'): Reply._of(guest['answer']),
      },
      left: _or(map, 'left', false),
      change: _or(map, 'change', false),
    );
  }

  final String calendar;
  final String id;

  /// What one saw of it, to say with a change or an answer.
  final String version;
  final Plan event;
  final String organiser;

  /// The one time asked for, by the date it was to begin on, and what it is.
  final Day? on;
  final What? oneWhat;

  /// The dates of its times that were changed on their own, or are not at all.
  final List<Day> apart;

  /// Those invited, in order, with what they answered.
  final Map<String, Reply?> guests;

  /// Who organises it is gone, and nobody has taken it over yet.
  final bool left;

  /// Whether the one here may change it.
  final bool change;

  bool get repeats => event.repeat != null;

  /// What it is at the time asked for, or at its first.
  What get what => oneWhat ?? event.what;
}

/// One time that something is on.
final class TimeView {
  const TimeView({
    required this.on,
    required this.start,
    required this.end,
    this.days,
    this.guess = false,
    this.brief,
  });

  factory TimeView.read(Object? said) {
    final map = _map(said);
    return TimeView(
      on: _need(map, 'on'),
      start: _time(_need(map, 'start')),
      end: _time(_need(map, 'end')),
      days: switch (map['days']) {
        null => null,
        [final first, final last] => (_day(first), _day(last)),
        _ => throw _bad('days that are not two'),
      },
      guess: _or(map, 'guess', false),
      brief: map['what'] == null ? null : Brief._read(map['what']),
    );
  }

  /// Which of the calendars asked for it is on.
  final String on;
  final DateTime start;
  final DateTime end;

  /// For whole days, the first and the last.
  final (Day, Day)? days;

  /// The service does not know the event's time zone, and took it for the one
  /// here.
  final bool guess;

  /// None if one sees only that something is.
  final Brief? brief;

  /// The first and the last day it is on, on this device.
  (Day, Day) get spans =>
      days ??
      (
        Day.of(start),
        // One that ends at midnight is not on the day that begins.
        Day.of(end.subtract(const Duration(milliseconds: 1))),
      );

  /// Told apart from the rest that is on.
  String get key => brief == null
      ? '$on/${start.millisecondsSinceEpoch}/${end.millisecondsSinceEpoch}'
      : '${brief!.calendar}/${brief!.event}/${brief!.date}';
}

/// An event at one time of it, in short.
final class Brief {
  const Brief({
    required this.calendar,
    required this.event,
    required this.date,
    required this.when,
    required this.organiser,
    this.title = '',
    this.place = '',
    this.private = false,
    this.free = false,
    this.remind = const [],
    this.repeats = false,
    this.guests = 0,
    this.invited = false,
    this.answer,
    this.left = false,
    this.change = false,
  });

  factory Brief._read(Object? said) {
    final map = _map(said);
    return Brief(
      calendar: _need(map, 'calendar'),
      event: _need(map, 'event'),
      date: _day(map['date']),
      when: _when(map),
      organiser: _need(map, 'organiser'),
      title: _or(map, 'title', ''),
      place: _or(map, 'place', ''),
      private: _or(map, 'private', false),
      free: _or(map, 'free', false),
      remind: _all(map, 'remind', _number),
      repeats: _or(map, 'repeats', false),
      guests: _or(map, 'guests', 0),
      invited: _or(map, 'invited', false),
      answer: Reply._of(map['answer']),
      left: _or(map, 'left', false),
      change: _or(map, 'change', false),
    );
  }

  /// Where it was made, and its id there.
  final String calendar;
  final String event;

  /// Which time of it, by the date it was to begin on.
  final Day date;

  /// As it was set, in its own time zone.
  final When when;
  final String organiser;
  final String title;
  final String place;
  final bool private;
  final bool free;
  final List<int> remind;
  final bool repeats;

  /// How many are invited.
  final int guests;

  /// Whether the one here is, and what they answered.
  final bool invited;
  final Reply? answer;
  final bool left;
  final bool change;
}

/// A time someone is busy, whatever with; [sure] once they said they come.
typedef BusyTime = ({DateTime start, DateTime end, bool sure});

/// Which times of an event that repeats something is about.
enum Scope { one, from, all }

/// What someone who follows is told.
sealed class CalendarNews {
  const CalendarNews();
}

final class Ready extends CalendarNews {
  const Ready();
}

/// What is on [calendars] is not as it was, nor, with [list], is the list.
final class Changed extends CalendarNews {
  const Changed(this.calendars, {this.list = false});
  final Set<String> calendars;
  final bool list;
}

final _random = Random.secure();

/// A name for something that is sent, so that sent twice it is done once.
String newId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

class CalendarClient {
  CalendarClient(this._backend);

  final Backend _backend;

  Future<_Said> _call(String method, Map<String, Object?> args) async =>
      _map(await _backend.call(calendarContract, 'calendar.$method', args));

  /// The calendars the one here has, their own first; or those that are the
  /// own of [of], as far as they are seen.
  Future<List<CalendarView>> list({List<String>? of}) async {
    final all = <CalendarView>[];
    String? after;
    do {
      final page = await _call('list', {'of': ?of, 'after': ?after});
      all.addAll(_all(page, 'calendars', CalendarView.read));
      after = _need(page, 'next');
    } while (after != null);
    return all;
  }

  /// One calendar, with whom it is shared.
  Future<CalendarView> look(String calendar) async =>
      CalendarView.read(await _call('look', {'calendar': calendar}));

  Future<CalendarView> make(String name, {required String id}) async =>
      CalendarView.read(await _call('make', {'id': id, 'name': name}));

  Future<CalendarView> name(
    String calendar,
    String name, {
    required String id,
  }) async => CalendarView.read(
    await _call('name', {'calendar': calendar, 'id': id, 'name': name}),
  );

  /// Says what [dot], or everyone, may do with it: nothing without a [level].
  Future<CalendarView> share(
    String calendar, {
    required String id,
    String? dot,
    Level? level,
  }) async => CalendarView.read(
    await _call('share', {
      'calendar': calendar,
      'id': id,
      'with': dot == null ? {'type': 'everyone'} : {'type': 'dot', 'dot': dot},
      'level': level?.name,
    }),
  );

  Future<void> delete(String calendar, {required String id}) =>
      _call('delete', {'calendar': calendar, 'id': id});

  /// All that is on [calendars] from [first] to [last], as days are in [zone].
  Future<List<TimeView>> between(
    Day first,
    Day last, {
    required String zone,
    required List<String> calendars,
  }) async {
    final all = <TimeView>[];
    int? from = 0;
    do {
      final page = await _call('between', {
        'first': '$first',
        'last': '$last',
        'zone': zone,
        'calendars': calendars,
        'from': from,
      });
      all.addAll(_all(page, 'times', TimeView.read));
      from = _need(page, 'next');
    } while (from != null);
    return all;
  }

  /// When each of [dots] is busy; null for one whose calendar is not seen.
  Future<Map<String, List<BusyTime>?>> busy(
    List<String> dots,
    Day first,
    Day last, {
    required String zone,
  }) async {
    final said = await _call('busy', {
      'dots': dots,
      'first': '$first',
      'last': '$last',
      'zone': zone,
    });
    return {
      for (final one in _all(said, 'dots', _map))
        _need<String>(one, 'dot'): one['busy'] == null
            ? null
            : _all(one, 'busy', (time) {
                final map = _map(time);
                return (
                  start: _time(_need(map, 'start')),
                  end: _time(_need(map, 'end')),
                  sure: _need<bool>(map, 'sure'),
                );
              }),
    };
  }

  Future<EventView> get(String calendar, String event, {Day? on}) async =>
      EventView.read(
        await _call('get', {
          'calendar': calendar,
          'event': event,
          if (on != null) 'on': '$on',
        }),
      );

  Future<EventView> add(
    String calendar,
    Plan event, {
    required String id,
  }) async => EventView.read(
    await _call('add', {
      'calendar': calendar,
      'id': id,
      'event': event.written,
    }),
  );

  /// Makes [seen] be [now]; at the one time [on], where only [Plan.what]
  /// counts, or from that time on, or at all of them.
  Future<EventView?> change(
    EventView seen,
    Plan now, {
    required String id,
    Scope scope = Scope.all,
    Day? on,
  }) => _changed('change', seen, id, {
    'to': switch (scope) {
      Scope.all => {'type': 'all', 'now': now.written},
      Scope.one => {'type': 'one', 'on': '${on!}', 'now': now.what.written},
      Scope.from => {'type': 'from', 'on': '${on!}', 'now': now.written},
    },
  });

  Future<EventView?> cancel(
    EventView seen, {
    required String id,
    Scope scope = Scope.all,
    Day? on,
  }) => _changed('cancel', seen, id, {
    'which': {'type': scope.name, if (scope != Scope.all) 'on': '${on!}'},
  });

  /// The one here, who is invited, comes or does not: to all its times, or to
  /// the one [on].
  Future<EventView?> answer(
    EventView seen,
    Reply reply, {
    required String id,
    Day? on,
  }) => _changed('answer', seen, id, {
    if (on != null) 'on': '$on',
    'answer': reply.name,
  });

  /// The event as it is then; null if it is no more.
  Future<EventView?> _changed(
    String method,
    EventView seen,
    String id,
    Map<String, Object?> what,
  ) async {
    final said = await _call(method, {
      'calendar': seen.calendar,
      'id': id,
      'event': seen.id,
      'seen': seen.version,
      ...what,
    });
    return said['event'] == null ? null : EventView.read(said['event']);
  }

  /// What changes from now on, and nothing of what was. It ends only with an
  /// error that following again would not mend by itself.
  Stream<CalendarNews> follow() =>
      _backend.open(calendarContract, 'calendar.follow').expand((event) sync* {
        switch (event.kind) {
          case 'ready':
            yield const Ready();
          case 'changed':
            final map = _map(event.data);
            yield Changed(
              _all(map, 'calendars', _text).toSet(),
              list: _or(map, 'list', false),
            );
        }
      });
}

// A home's calendars, made up for the tests: the rules of kuri-dot's that the
// page leans on, for as many dots as there are, each with a backend of its own.
//
// The clocks here are those of `Asia/Shanghai`, wherever the tests run, and
// those of `America/New_York` are 13 hours behind them.

import 'dart:async';

import 'package:kuri_calendar/src/api.dart';
import 'package:kuri_calendar/src/day.dart';
import 'package:kuri_calendar/src/when.dart';
import 'package:kuri_shell/kuri_shell.dart';

const here = 'Asia/Shanghai';
const _ahead = {here: 0, 'America/New_York': 13 * 60, 'UTC': 8 * 60};

class FakeCalendars {
  FakeCalendars(this.dots) {
    for (final dot in dots) {
      calendars[ownOf(dot)] = FakeCalendar(ownOf(dot), dot, null)
        ..everyone = Level.busy;
    }
  }

  final List<String> dots;
  final calendars = <String, FakeCalendar>{};
  final _at = <String, FakeCalendarBackend>{};
  int _made = 0;

  /// The most times in one answer.
  int perPage = 1000;

  FakeCalendarBackend at(String dot) =>
      _at[dot] ??= FakeCalendarBackend._(this, dot);

  FakeEvent add(String dot, Plan plan, {String? calendar, String? id}) {
    final event = FakeEvent(id ?? 'e${++_made}', dot, plan);
    calendars[calendar ?? ownOf(dot)]!.events[event.id] = event;
    tell(list: false);
    return event;
  }

  /// Something at that hour of [day], as the clocks here show it.
  FakeEvent on(
    String dot,
    Day day,
    int hour,
    String title, {
    int minutes = 60,
    List<String> guests = const [],
    Repeat? repeat,
    List<int> remind = const [],
    String? calendar,
    bool private = false,
  }) => add(
    dot,
    Plan(
      What(
        when: Timed(Wall(day, hour * 60), Wall(day, hour * 60 + minutes), here),
        title: title,
        remind: remind,
        private: private,
      ),
      guests: guests,
      repeat: repeat,
    ),
    calendar: calendar,
  );

  String make(String dot, String name, {String? id}) {
    final calendar = FakeCalendar('made_${id ?? ++_made}', dot, name);
    calendars[calendar.id] = calendar;
    tell();
    return calendar.id;
  }

  /// Everyone is told of everything: a page that asks again for nothing is
  /// none the worse.
  void tell({bool list = true}) {
    for (final backend in _at.values) {
      backend._emit('changed', {
        'calendars': <String>[],
        'list': list,
        'cursor': '1',
      });
    }
  }
}

class FakeCalendar {
  FakeCalendar(this.id, this.owner, this.name);

  final String id;
  final String owner;
  String? name;
  Level? everyone;
  final shared = <String, Level>{};
  final events = <String, FakeEvent>{};

  Level? level(String dot) => dot == owner
      ? Level.manage
      : [
          ?everyone,
          ?shared[dot],
        ].fold<Level?>(null, (most, l) => most == null || l >= most ? l : most);
}

class FakeEvent {
  FakeEvent(this.id, this.organiser, this.plan);

  final String id;
  String organiser;
  Plan plan;
  int version = 1;
  bool left = false;

  /// Its times that were changed on their own; none for one that is not.
  final once = <Day, What?>{};
  final answers = <String, Reply>{};
  final onceAnswers = <(Day, String), Reply>{};

  Reply? answer(String dot, Day? on) => onceAnswers[(on, dot)] ?? answers[dot];

  What? at(Day on) => once.containsKey(on)
      ? once[on]
      : plan.what.copy(when: plan.what.when.plusDays(on.since(_first)));

  Day get _first => plan.what.when.first;

  Iterable<Day> dates(Day last) => plan.repeat == null
      ? [_first]
      : plan.repeat!.dates(_first).takeWhile((day) => !(day > last));
}

class FakeCalendarBackend implements Backend {
  FakeCalendarBackend._(this._all, this.dot);

  final FakeCalendars _all;
  final String dot;

  /// What was asked, in order.
  final asked = <(String method, Map<String, Object?> args)>[];

  /// Method → what refuses it, until it is taken away.
  final fails = <String, BackendError>{};

  /// Method → what its answer waits for.
  final holds = <String, Completer<void>>{};

  bool ready = true;
  final _following = <StreamController<Event>>[];
  int get following => _following.length;
  int _told = 0;

  int count(String method) => asked.where((a) => a.$1 == method).length;
  Map<String, Object?> last(String method) =>
      asked.lastWhere((a) => a.$1 == method).$2;

  void _emit(String kind, Map<String, Object?> data) {
    for (final to in [..._following]) {
      to.add(Event(resume: '${++_told}', kind: kind, data: data));
    }
  }

  void end(String code) {
    for (final to in [..._following]) {
      to
        ..addError(BackendError(code))
        ..close();
    }
    _following.clear();
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    if ((contract, method) != ('calendar/1', 'calendar.follow')) {
      throw ArgumentError('$contract $method');
    }
    late final StreamController<Event> to;
    to = StreamController(
      onListen: () {
        if (!ready) return;
        _following.add(to);
        to.add(Event(resume: '$_told', kind: 'ready', data: const {}));
      },
      onCancel: () => _following.remove(to),
    );
    return to.stream;
  }

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    if (contract != 'calendar/1') throw BackendError('undeclared');
    checkValue(args);
    final said = (args! as Map).cast<String, Object?>();
    asked.add((method, said));
    if (fails[method] case final e?) throw e;
    final answer = _answer(method, said);
    await holds[method]?.future;
    checkValue(answer);
    return answer;
  }

  Never _no(String code) => throw BackendError(code);

  FakeCalendar _calendar(Object? id, [Level least = Level.busy]) {
    final calendar = _all.calendars[id];
    final level = calendar?.level(dot);
    if (calendar == null || level == null) _no('not_found');
    if (!(level >= least)) _no('not_allowed');
    return calendar;
  }

  bool _sees(FakeCalendar c, FakeEvent e) =>
      e.plan.guests.contains(dot) ||
      e.organiser == dot ||
      (c.level(dot) ?? Level.busy) >=
          (e.plan.what.private ? Level.write : Level.read);

  (FakeCalendar, FakeEvent) _event(Map<String, Object?> said) {
    final c = _all.calendars[said['calendar']];
    final e = c?.events[said['event']];
    if (c == null || e == null || !_sees(c, e)) _no('not_found');
    return (c, e);
  }

  bool _may(FakeCalendar c, FakeEvent e) =>
      !e.left &&
      (e.organiser == dot || (c.level(dot) ?? Level.busy) >= Level.write);

  Map<String, Object?> _viewOf(FakeCalendar c, {bool look = false}) => {
    'id': c.id,
    'name': c.name,
    'owner': c.owner,
    'level': c.level(dot)!.name,
    'shared': look && c.level(dot) == Level.manage
        ? {
            'everyone': c.everyone?.name,
            'dots': [
              for (final MapEntry(:key, :value) in c.shared.entries)
                {'dot': key, 'level': value.name},
            ],
          }
        : null,
  };

  Map<String, Object?> _eventOf(FakeCalendar c, FakeEvent e, [Day? on]) => {
    'calendar': c.id,
    'id': e.id,
    'version': 'v${e.version}',
    'by': e.organiser,
    'at': 0,
    'event': e.plan.written,
    'on': on == null
        ? null
        : {'date': '$on', 'what': (e.at(on) ?? _no('not_found')).written},
    'apart': [for (final day in e.once.keys) '$day'],
    'guests': [
      for (final guest in e.plan.guests)
        {'dot': guest, 'answer': e.answer(guest, on)?.name},
    ],
    'organiser': e.organiser,
    if (e.left) 'left': true,
    'change': _may(c, e),
  };

  DateTime _instant(Wall wall, String zone) {
    final at = wall.plus(_ahead[zone] ?? _no('bad_time'));
    return DateTime(at.day.year, at.day.month, at.day.day, 0, at.minute);
  }

  /// All that is on [calendar] between two days, and which time of it.
  Iterable<(FakeCalendar, FakeEvent, Day, What, DateTime, DateTime)> _on(
    String calendar,
    Day first,
    Day last,
  ) sync* {
    for (final home in _all.calendars.values) {
      for (final e in home.events.values) {
        final owner = _all.calendars[calendar]!;
        final on =
            home.id == calendar ||
            owner.name == null && e.plan.guests.contains(owner.owner);
        if (!on) continue;
        for (final date in e.dates(last.plus(2))) {
          final what = e.at(date);
          if (what == null) continue;
          final (start, end) = switch (what.when) {
            Timed(:final start, :final end, :final zone) => (
              _instant(start, zone),
              _instant(end, zone),
            ),
            Whole(:final first, :final last) => (
              first.start,
              last.plus(1).start,
            ),
          };
          if (end.isAfter(first.start) && start.isBefore(last.plus(1).start)) {
            yield (home, e, date, what, start, end);
          }
        }
      }
    }
  }

  Object? _answer(String method, Map<String, Object?> said) {
    Day day(String key) => Day.parse(said[key]! as String);
    switch (method) {
      case 'calendar.list':
        final of = said['of'] as List?;
        final its = [
          for (final c in _all.calendars.values)
            if (of == null
                ? c.owner == dot ||
                      c.shared.containsKey(dot) ||
                      c.name != null && c.level(dot) != null
                : c.name == null &&
                      of.contains(c.owner) &&
                      c.level(dot) != null)
              c,
        ];
        its.sort(
          (a, b) => (a.id == ownOf(dot) ? 0 : 1) - (b.id == ownOf(dot) ? 0 : 1),
        );
        return {
          'calendars': [for (final c in its) _viewOf(c)],
          'next': null,
        };
      case 'calendar.look':
        return _viewOf(_calendar(said['calendar']), look: true);
      case 'calendar.make':
        final id = _all.make(
          dot,
          said['name']! as String,
          id: said['id']! as String,
        );
        return _viewOf(_all.calendars[id]!, look: true);
      case 'calendar.name':
        final c = _calendar(said['calendar'], Level.manage)
          ..name = said['name']! as String;
        _all.tell();
        return _viewOf(c, look: true);
      case 'calendar.delete':
        _all.calendars.remove(_calendar(said['calendar'], Level.manage).id);
        _all.tell();
        return <String, Object?>{};
      case 'calendar.share':
        final c = _calendar(said['calendar'], Level.manage);
        final level = Level.values.asNameMap()[said['level']];
        if (said['with'] case {'dot': final String to}) {
          level == null ? c.shared.remove(to) : c.shared[to] = level;
        } else {
          c.everyone = level;
        }
        _all.tell();
        return _viewOf(c, look: true);
      case 'calendar.between':
        return _between(said, day('first'), day('last'));
      case 'calendar.busy':
        return {
          'dots': [
            for (final to in said['dots']! as List)
              {
                'dot': to,
                'busy': _all.calendars[ownOf('$to')]?.level(dot) == null
                    ? null
                    : [
                        for (final (_, e, date, what, start, end) in _on(
                          ownOf('$to'),
                          day('first'),
                          day('last'),
                        ))
                          if (!what.free && e.answer('$to', date) != Reply.no)
                            {
                              'start': start.millisecondsSinceEpoch,
                              'end': end.millisecondsSinceEpoch,
                              'sure':
                                  e.organiser == to ||
                                  e.answer('$to', date) == Reply.yes,
                            },
                      ],
              },
          ],
        };
      case 'calendar.get':
        final (c, e) = _event(said);
        return _eventOf(c, e, said['on'] == null ? null : day('on'));
      case 'calendar.add':
        final c = _calendar(said['calendar'], Level.write);
        final plan = _plan(said['event']);
        if (plan.guests.contains(c.owner)) _no('bad_content');
        final e = _all.add(
          dot,
          plan,
          calendar: c.id,
          id: said['id']! as String,
        );
        return _eventOf(c, e);
      case 'calendar.change' || 'calendar.cancel':
        final (c, e) = _event(said);
        if (!_may(c, e)) _no('not_allowed');
        if (said['seen'] != 'v${e.version}') _no('changed');
        return method == 'calendar.change'
            ? _change(c, e, said['to']! as Map, said['id']! as String)
            : _cancel(c, e, said['which']! as Map);
      case 'calendar.answer':
        final (c, e) = _event(said);
        if (!e.plan.guests.contains(dot)) _no('not_allowed');
        final reply = Reply.values.byName(said['answer']! as String);
        if (said['on'] == null) {
          e.answers[dot] = reply;
        } else {
          e.onceAnswers[(day('on'), dot)] = reply;
        }
        _all.tell(list: false);
        return {'event': _eventOf(c, e)};
    }
    _no('not_found');
  }

  Plan _plan(Object? said) {
    // As the page reads one of the service's, so that both ends are held to
    // the same words.
    final plan = EventView.read({
      'calendar': '',
      'id': '',
      'version': '',
      'organiser': '',
      'event': said,
    }).event;
    if (plan.repeat case final repeat?) {
      final first = plan.what.when.first;
      if (repeat.dates(first).firstOrNull != first) _no('bad_time');
    }
    if (plan.what.when case Timed(:final minutes) when minutes <= 0) {
      _no('bad_time');
    }
    return plan;
  }

  Object? _change(
    FakeCalendar c,
    FakeEvent e,
    Map<Object?, Object?> to,
    String id,
  ) {
    var now = e;
    switch (to['type']) {
      case 'all':
        e.plan = _plan(to['now']);
      case 'one':
        final on = Day.parse(to['on']! as String);
        e.once[on] = _plan({'what': to['now']}).what;
      case 'from':
        final on = Day.parse(to['on']! as String);
        if (on == e._first) _no('bad_request');
        final plan = _plan(to['now']);
        e.plan = Plan(
          e.plan.what,
          repeat: e.plan.repeat!.ending(last: on.plus(-1)),
          guests: e.plan.guests,
        );
        now = c.events[id] = FakeEvent(id, e.organiser, plan);
    }
    e.version++;
    _all.tell(list: false);
    return {'event': _eventOf(c, now)};
  }

  Object? _cancel(FakeCalendar c, FakeEvent e, Map<Object?, Object?> which) {
    switch (which['type']) {
      case 'all':
        c.events.remove(e.id);
      case 'one':
        e.once[Day.parse(which['on']! as String)] = null;
      case 'from':
        e.plan = Plan(
          e.plan.what,
          repeat: e.plan.repeat!.ending(
            last: Day.parse(which['on']! as String).plus(-1),
          ),
          guests: e.plan.guests,
        );
    }
    e.version++;
    _all.tell(list: false);
    return {'event': c.events.containsKey(e.id) ? _eventOf(c, e) : null};
  }

  Object? _between(Map<String, Object?> said, Day first, Day last) {
    final found = <String, (int, Map<String, Object?>)>{};
    for (final id in said['calendars']! as List) {
      final c = _calendar(id);
      for (final (home, e, date, what, start, end) in _on(c.id, first, last)) {
        final sees = _sees(home, e);
        final key = '${home.id}/${e.id}/$date';
        final rank = (sees ? 2 : 0) + (home.id == c.id ? 1 : 0);
        if (found[key] case (final there, _) when there >= rank) continue;
        found[key] = (
          rank,
          {
            'on': c.id,
            'start': start.millisecondsSinceEpoch,
            'end': end.millisecondsSinceEpoch,
            'days': switch (what.when) {
              Whole(:final first, :final last) => ['$first', '$last'],
              _ => null,
            },
            'what': !sees
                ? null
                : {
                    'calendar': home.id,
                    'event': e.id,
                    'date': '$date',
                    'when': what.when.written,
                    'title': what.title,
                    'place': what.place,
                    'private': what.private,
                    'free': what.free,
                    'remind': [...what.remind],
                    'repeats': e.plan.repeat != null,
                    'guests': e.plan.guests.length,
                    'invited': e.plan.guests.contains(dot),
                    'answer': e.answer(dot, date)?.name,
                    'organiser': e.organiser,
                    if (e.left) 'left': true,
                    'change': _may(home, e),
                  },
          },
        );
      }
    }
    final all = [for (final (_, time) in found.values) time]
      ..sort((a, b) => (a['start']! as int).compareTo(b['start']! as int));
    final from = said['from'] as int? ?? 0;
    final to = from + _all.perPage;
    return {
      'times': all.skip(from).take(_all.perPage).toList(),
      'next': to < all.length ? to : null,
    };
  }

  @override
  Transfer upload(
    String contract,
    String method,
    Stream<List<int>> bytes, {
    required String name,
    required String type,
    required int length,
    Object? args,
  }) => throw UnimplementedError();

  @override
  Future<Download> download(String contract, String method, [Object? args]) =>
      throw UnimplementedError();
}

class FakeHousehold implements Who {
  FakeHousehold(this.id);

  final String id;

  static const dots = {
    'ana': Dot(id: 'ana', name: 'Ana'),
    'bo': Dot(id: 'bo', name: 'Bo'),
    'cy': Dot(id: 'cy', name: 'Cy'),
  };

  @override
  Dot get me => dots[id]!;

  @override
  Stream<Dot?> get changes => Stream.value(me);

  @override
  bool may(String action, {String? on}) => true;

  @override
  Future<Map<String, Dot>> named(Iterable<String> ids) async => {
    for (final id in ids)
      id: dots[id] ?? Dot(id: id, name: 'Someone who left', gone: true),
  };

  @override
  Future<({List<Dot> dots, String? next, bool more})> reachable(
    String query, {
    String? cursor,
  }) async => (
    dots: [
      for (final dot in dots.values)
        if (dot.id != id &&
            dot.name.toLowerCase().contains(query.toLowerCase()))
          dot,
    ],
    next: null,
    more: false,
  );
}

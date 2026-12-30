// The calendars of the one here, kept as they change: which there are, which
// of them are shown, and what is on them on the days that are looked at.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'day.dart';
import 'names.dart';
import 'when.dart';

/// Whether the same may work if it is asked again.
bool mayPass(BackendError e) =>
    e.offline ||
    const {
      'storage',
      'unavailable',
      'rate_limited',
      'timeout',
    }.contains(e.code);

/// How long to wait before the [n]th try again, from 1.
Duration waitOf(int n) =>
    Duration(seconds: (1 << (n - 1).clamp(0, 5)).clamp(1, 30));

/// How many colours a calendar may have: see `hues` in parts.dart.
const colours = 8;

/// Some days, and what is on them.
class Sheet {
  Sheet._(this.first, this.last);

  final Day first;
  final Day last;

  /// None until it was read.
  List<TimeView>? times;

  /// Why it could not be read.
  BackendError? trouble;

  bool _stale = true;
  bool _reading = false;
  int _tries = 0;
  Timer? _again;
}

class Calendars extends ChangeNotifier {
  Calendars(
    Shell shell, {
    this.patience = const Duration(seconds: 4),
    this.now = DateTime.now,
  }) : client = CalendarClient(shell.backend),
       host = shell.host,
       names = Names(shell.who) {
    names.addListener(_named);
  }

  final CalendarClient client;
  final Host host;
  final Names names;

  /// How long the service may take to say that it listens before the list is
  /// asked for all the same: that says what is wrong.
  final Duration patience;

  /// The time, which a test sets.
  final DateTime Function() now;

  Day get today => Day.of(now());

  StreamSubscription<CalendarNews>? _following;
  Timer? _late;
  Timer? _again;
  Timer? _others;
  int _tries = 0;
  int _asked = 0;
  bool _done = false;

  /// Whether the list was read.
  bool get loaded => _loaded;
  bool _loaded = false;

  /// Why the list could not be read, or is not kept up any more.
  BackendError? get trouble => _stopped ?? _trouble;
  BackendError? _trouble;
  BackendError? _stopped;

  /// Those the one here has, their own first.
  List<CalendarView> get mine => _mine;
  List<CalendarView> _mine = const [];

  /// The own ones of others, that the one here looks at.
  List<CalendarView> get beside => _beside;
  List<CalendarView> _beside = const [];

  CalendarView? operator [](String id) {
    for (final c in _mine) {
      if (c.id == id) return c;
    }
    for (final c in _beside) {
      if (c.id == id) return c;
    }
    return null;
  }

  CalendarView? get own =>
      _mine.where((c) => names.isMe(c.owner) && c.isOwn).firstOrNull;

  /// Those the one here may put something on.
  List<CalendarView> get writable => [
    for (final c in [..._mine, ..._beside])
      if (c.level >= Level.write) c,
  ];

  /// What a calendar is called: someone's own after them.
  String nameOf(CalendarView c) => c.name ?? names.of(c.owner);

  // What this device keeps: who is looked at, what is hidden, the colours.

  var _besideDots = <String>[];
  var _hidden = <String>{};
  var _colours = <String, int>{};
  late Future<void> _kept = _readKept();

  /// Whose that is, once it was read: null if they were not named yet.
  String? _whose;
  bool _had = false;

  /// What the person changed while they were not named: it goes on top of what
  /// is kept under their name.
  final _since = <void Function()>[];

  static const _key = 'shown';

  Future<void> _readKept() async {
    do {
      final whose = names.me?.id;
      String? kept;
      try {
        kept = await host.kept(_key);
      } catch (_) {
        // As if there were none.
      }
      _whose = whose;
      _besideDots = [];
      _hidden = {};
      _colours = {};
      try {
        if (jsonDecode(kept ?? '') case {
          'beside': final List<Object?> beside,
          'hidden': final List<Object?> hidden,
          'colours': final Map<Object?, Object?> colours,
        }) {
          _besideDots = [...beside.whereType<String>()];
          _hidden = {...hidden.whereType<String>()};
          _colours = {
            for (final MapEntry(:key, :value) in colours.entries)
              if ((key, value) case (final String id, final int n)) id: n,
          };
        }
      } catch (_) {
        // None yet, another version's, or cut short.
      }
      for (final change in _since) {
        change();
      }
    } while (names.me?.id != _whose);
    _had = true;
    if (_since.isNotEmpty) _keep();
  }

  /// They are named now, and what they keep is under that name.
  void _named() {
    final me = names.me?.id;
    if (_done || !_had || me == null || me == _whose) return;
    _had = false;
    _kept = _readKept();
    unawaited(
      _kept.then((_) {
        if (_done) return;
        _spoil();
        notifyListeners();
        unawaited(refresh());
      }),
    );
  }

  void _change(void Function() what) {
    what();
    if (!_had || _whose == null || _whose != names.me?.id) _since.add(what);
    _keep();
  }

  void _keep() {
    // Read again first, or it would be written over.
    if (!_had || _whose != names.me?.id) return;
    if (_whose != null) _since.clear();
    unawaited(
      host.keep(
        _key,
        jsonEncode({
          'beside': _besideDots,
          'hidden': [..._hidden],
          'colours': _colours,
        }),
      ),
    );
  }

  bool shows(String calendar) => !_hidden.contains(calendar);

  void show(String calendar, bool on) {
    if (on == shows(calendar)) return;
    _change(() => on ? _hidden.remove(calendar) : _hidden.add(calendar));
    _spoil();
    notifyListeners();
  }

  /// Which of the [colours] it has: the one that was picked, or else its own
  /// from the start, the same on every device.
  int colourOf(String calendar) =>
      (_colours[calendar] ??
          (calendar == own?.id
              ? 0
              : 1 +
                    calendar.codeUnits.fold(
                          0,
                          (h, c) => (h * 31 + c) & 0xffff,
                        ) %
                        (colours - 1))) %
      colours;

  void paint(String calendar, int colour) {
    _change(() => _colours[calendar] = colour);
    notifyListeners();
  }

  bool looksAt(String dot) => _besideDots.contains(dot);

  /// Shows [dot]'s own calendar beside those of the one here, or no longer.
  /// False if they are too many.
  bool lookAt(String dot, bool on) {
    if (on == looksAt(dot)) return true;
    if (on && _besideDots.length >= maxDots) return false;
    _change(() {
      _besideDots.remove(dot);
      // Of what is kept under their name there may be more.
      if (!on || _besideDots.length >= maxDots) return;
      _besideDots.add(dot);
      _hidden.remove(ownOf(dot));
    });
    if (!on) {
      _beside = [
        for (final c in _beside)
          if (c.owner != dot) c,
      ];
    }
    _spoil();
    unawaited(refresh());
    notifyListeners();
    return true;
  }

  // Following.

  /// Begins to follow, or begins again after it ended.
  void start() {
    if (_done) return;
    unawaited(_following?.cancel());
    _anew?.cancel();
    _stopped = null;
    _following = client.follow().listen(_heard, onError: _ended);
    _late?.cancel();
    _late = Timer(patience, () {
      if (!_loaded) unawaited(refresh());
    });
    // Nobody is told of what changes on the calendar of someone else, unless
    // it is shared with them.
    _others ??= Timer.periodic(const Duration(minutes: 5), (_) {
      if (_besideDots.isNotEmpty && host.seen.value) _spoil();
    });
    notifyListeners();
  }

  /// The person looks here again.
  void look() {
    if (_stopped != null) return start();
    if (_besideDots.isNotEmpty) _spoil();
  }

  /// Something is being written that would be lost.
  bool writing = false;

  final _heardOf = StreamController<void>.broadcast(sync: true);

  /// Whenever something on them may be another than it was.
  Stream<void> get moved => _heardOf.stream;

  void _heard(CalendarNews news) {
    if (news is! Ready) _over = 0;
    switch (news) {
      case Ready():
        _late?.cancel();
        // What was told of while nobody listened is not known.
        unawaited(refresh());
        _spoil();
      case Changed(:final list):
        if (list) unawaited(refresh());
        _spoil();
    }
  }

  /// How often in a row it ended with no more heard than that it began.
  int _over = 0;
  Timer? _anew;

  void _ended(Object e) {
    if (e is! BackendError) throw e;
    unawaited(_following?.cancel());
    _following = null;
    if (e.code == 'resume_expired') {
      // At once, but not round and round.
      if (_over++ == 0) return start();
      _anew = Timer(waitOf(_over - 1), start);
      return;
    }
    _stopped = e;
    notifyListeners();
  }

  /// Reads which calendars there are.
  Future<void> refresh() async {
    final mine = ++_asked;
    _again?.cancel();
    await _kept;
    try {
      final others = [..._besideDots];
      final [all, theirs] = await Future.wait([
        client.list(),
        others.isEmpty
            ? Future.value(const <CalendarView>[])
            : client.list(of: others),
      ]);
      if (_done || mine != _asked) return;
      final before = _shown;
      final late = _trouble != null;
      _loaded = true;
      _trouble = null;
      _tries = 0;
      // Someone may be called something else by now.
      names.again();
      _mine = all;
      final has = {for (final c in all) c.id};
      _beside = [
        for (final dot in others)
          for (final c in theirs)
            if (c.owner == dot && !has.contains(c.id)) c,
      ];
      // Whoever shares theirs, or shows it no longer, is not looked at.
      final looked = {for (final c in _beside) c.owner};
      final gone = {...others}.difference(looked);
      if (gone.isNotEmpty) {
        _besideDots.removeWhere(gone.contains);
        _keep();
      }
      if (late || !setEquals(before.toSet(), _shown.toSet())) _spoil();
      notifyListeners();
      _sheets.values.forEach(_read);
    } on BackendError catch (e) {
      if (_done || mine != _asked) return;
      _trouble = e;
      if (mayPass(e)) _again = Timer(e.retryAfter ?? waitOf(++_tries), refresh);
      notifyListeners();
    }
  }

  // What is on.

  final _sheets = <(Day, Day), Sheet>{};
  (Day, Day)? _open;

  /// How many are kept beside the one that is looked at.
  static const _most = 12;

  /// Those that are shown, by id.
  List<String> get _shown => [
    for (final c in [..._mine, ..._beside])
      if (shows(c.id)) c.id,
  ].take(maxAsked).toList();

  /// What is on from [first] to [last], which are read, and read again as they
  /// change for as long as they are the ones asked for last.
  Sheet open(Day first, Day last) {
    final key = (first, last);
    final another = _open != key;
    _open = key;
    // The one asked for last is the last to be dropped.
    final sheet = _sheets.remove(key) ?? Sheet._(first, last);
    _sheets[key] = sheet;
    while (_sheets.length > _most) {
      _sheets.remove(_sheets.keys.first)!._again?.cancel();
    }
    // This is asked at every frame: what failed is read again in its time, or
    // when the person says so.
    if (another || sheet.trouble == null) _read(sheet);
    return sheet;
  }

  /// When [event] is on the clocks here, at the time it was asked for: null if
  /// it is on none of the calendars of the one here.
  Future<TimeView?> timeOf(EventView event) async {
    final date = event.on ?? event.event.what.when.first;
    bool same(TimeView time) => switch (time.brief) {
      final what? =>
        what.calendar == event.calendar &&
            what.event == event.id &&
            what.date == date,
      null => false,
    };
    final when = event.what.when;
    // The same clocks and the same date: nothing to ask.
    if (when is Timed && when.zone == host.zone && _sheets.isNotEmpty) {
      for (final sheet in _sheets.values) {
        final found = sheet.times?.where(same).firstOrNull;
        if (found != null && !sheet._stale) return found;
      }
    }
    await _listed();
    // It is on the one that it was put on, or on that of whoever is invited;
    // the others are asked only if it is on neither, as one of them may be
    // gone by now.
    final near = {if (this[event.calendar] != null) event.calendar, ?own?.id};
    final far = {for (final c in _mine) c.id}.difference(near);
    for (final ids in [near, far]) {
      if (ids.isEmpty) continue;
      try {
        final times = await client.between(
          // There are 26 hours between the first clocks and the last.
          when.first.plus(-2),
          when.first.plus(2),
          zone: host.zone,
          calendars: ids.take(maxAsked).toList(),
        );
        if (times.where(same).firstOrNull case final found?) return found;
      } on BackendError catch (e) {
        // That says nothing of the event.
        if (!_isGone(e)) rethrow;
      }
    }
    return null;
  }

  /// Once it is known which calendars there are, or that it cannot be now.
  Future<void> _listed() async {
    if (_loaded || _trouble != null || _done) return;
    final known = Completer<void>();
    void look() {
      if (!known.isCompleted && (_loaded || _trouble != null)) known.complete();
    }

    addListener(look);
    await known.future;
    if (!_done) removeListener(look);
  }

  /// One of the calendars is not there any more, or not for the one here.
  static bool _isGone(BackendError e) =>
      e.code == 'not_found' || e.code == 'not_allowed';

  /// Once what is looked at was read again after a change; or was not, soon
  /// enough.
  Future<void> settled() async {
    for (var n = 0; n < 60 && !_done; n++) {
      final sheet = _sheets[_open];
      if (sheet == null || !sheet._stale && !sheet._reading) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  void _spoil() {
    if (_done) return;
    for (final sheet in _sheets.values) {
      sheet._stale = true;
      _read(sheet);
    }
    _heardOf.add(null);
  }

  /// Reads those days again.
  Future<void> again() async {
    if (_stopped != null) return start();
    for (final sheet in _sheets.values) {
      sheet
        .._stale = true
        .._tries = 0;
    }
    await refresh();
  }

  Future<void> _read(Sheet sheet) async {
    if (!_loaded ||
        !sheet._stale ||
        sheet._reading ||
        _open != (sheet.first, sheet.last)) {
      return;
    }
    sheet._again?.cancel();
    sheet._reading = true;
    // Whoever asks may be drawing just now.
    await null;
    try {
      // What changes meanwhile makes it stale again.
      while (sheet._stale && !_done) {
        sheet._stale = false;
        final ids = _shown;
        try {
          sheet.times = ids.isEmpty
              ? const <TimeView>[]
              : await client.between(
                  sheet.first,
                  sheet.last,
                  zone: host.zone,
                  calendars: ids,
                );
        } on BackendError catch (e) {
          if (!_isGone(e) || listEquals(ids, _shown)) rethrow;
          // It is known by now which there are.
          sheet._stale = true;
          continue;
        }
        sheet
          ..trouble = null
          .._tries = 0;
      }
    } on BackendError catch (e) {
      sheet
        .._stale = true
        ..trouble = e;
      if (_done) return;
      // The list says which there are.
      final gone = _isGone(e);
      if (mayPass(e) || gone && sheet._tries < 3) {
        sheet._again = Timer(e.retryAfter ?? waitOf(++sheet._tries), () {
          // Reads the days, too, once it knows.
          unawaited(gone ? refresh() : _read(sheet));
        });
      }
    } finally {
      sheet._reading = false;
    }
    if (!_done) notifyListeners();
  }

  // What is done to them.

  Future<T> _then<T>(Future<T> Function() ask) async {
    final T done;
    try {
      done = await ask();
    } on BackendError catch (e) {
      // It may have changed under the hand of the one here.
      if (!e.offline && e.code == 'changed') _spoil();
      rethrow;
    }
    if (!_done) _spoil();
    return done;
  }

  Future<EventView> add(String calendar, Plan event, {required String id}) {
    show(calendar, true);
    return _then(() => client.add(calendar, event, id: id));
  }

  Future<EventView?> change(
    EventView seen,
    Plan now, {
    required String id,
    Scope scope = Scope.all,
    Day? on,
  }) => _then(() => client.change(seen, now, id: id, scope: scope, on: on));

  Future<EventView?> cancel(
    EventView seen, {
    required String id,
    Scope scope = Scope.all,
    Day? on,
  }) => _then(() => client.cancel(seen, id: id, scope: scope, on: on));

  Future<EventView?> answer(
    EventView seen,
    Reply reply, {
    required String id,
    Day? on,
  }) => _then(() => client.answer(seen, reply, id: id, on: on));

  Future<CalendarView> make(String name, {required String id}) async {
    final made = await client.make(name, id: id);
    await refresh();
    return made;
  }

  Future<CalendarView> rename(
    String calendar,
    String name, {
    required String id,
  }) async {
    final now = await client.name(calendar, name, id: id);
    await refresh();
    return now;
  }

  Future<void> delete(String calendar, {required String id}) async {
    await client.delete(calendar, id: id);
    await refresh();
    _spoil();
  }

  void stop() {
    if (_done) return;
    _done = true;
    _late?.cancel();
    _again?.cancel();
    _anew?.cancel();
    _others?.cancel();
    for (final sheet in _sheets.values) {
      sheet._again?.cancel();
    }
    unawaited(_following?.cancel());
    unawaited(_heardOf.close());
    names.dispose();
    dispose();
  }

  bool get done => _done;
}

/// What an event becomes when [was], which the person saw at the time [on], is
/// made [now] by them at [scope]: only what they changed is changed, so that
/// what others changed meanwhile, or what one time has of its own, stays.
///
/// It repeats as before without a [repeat], and not any more if it is to be
/// [once]. With [Scope.one] only its [Plan.what] counts.
Plan eventOf(
  EventView seen,
  What was,
  What now, {
  required Scope scope,
  required Day on,
  Repeat? repeat,
  bool once = false,
  List<String>? guests,
}) {
  T pick<T>(T base, T was, T now) => now == was ? base : now;
  final whole = seen.event;
  final base = scope == Scope.all ? whole.what : seen.what;
  List<int> remind = listEquals(was.remind, now.remind)
      ? base.remind
      : now.remind;
  When when = pick(seen.what.when, was.when, now.when);
  var rule = once ? null : repeat ?? whole.repeat;
  // By how many days this time begins later than it was to. It may have been
  // put on another day before, alone: the others do not follow it there unless
  // the person puts it on another now.
  final by = when.first == (was.when == now.when ? seen.what : was).when.first
      ? 0
      : when.first.since(on);
  // Another of its days of the week than the first one's: that one goes along,
  // and the first stays where it is.
  final another =
      whole.repeat?.every == Every.week &&
      on.weekday != whole.what.when.first.weekday;
  if (scope == Scope.all && seen.repeats) {
    if (was.when == now.when) {
      when = base.when;
    } else if (another) {
      when = when.plusDays(whole.what.when.first.since(when.first));
    } else {
      // The first is as much later, and as long.
      when = when.plusDays(whole.what.when.first.plus(by).since(when.first));
    }
  }
  if (scope == Scope.from && seen.repeats && repeat == null && !once) {
    when = when.plusDays(on.plus(by).since(when.first));
  }
  if (scope == Scope.from && repeat == null && rule?.count != null) {
    // Those before are counted off.
    final before = whole.repeat!
        .dates(whole.what.when.first)
        .takeWhile((day) => day < on)
        .length;
    rule = rule!.ending(count: (rule.count! - before).clamp(1, maxCount));
  }
  if (rule != null && repeat == null && was.when != now.when && by != 0) {
    rule = rule.moved(on, on.plus(by));
  }
  if (rule != null && scope != Scope.one) {
    // The first is one of the days it is said to be on.
    final first = rule.dates(when.first).firstOrNull;
    if (first != null) when = when.plusDays(first.since(when.first));
  }
  return Plan(
    base.copy(
      when: when,
      title: pick(base.title, was.title, now.title),
      place: pick(base.place, was.place, now.place),
      notes: pick(base.notes, was.notes, now.notes),
      private: pick(base.private, was.private, now.private),
      free: pick(base.free, was.free, now.free),
      remind: remind,
    ),
    repeat: rule,
    guests: guests ?? whole.guests,
  );
}

// What comes next on the calendars of the one here: whoever shows a calendar
// reminds of what is on it, and tells of what one is invited to. The service
// tells of neither.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'calendars.dart';

/// What the notices say, in the language of the page.
typedef Telling = ({
  Notice Function(TimeView time) reminder,
  Notice Function(TimeView time, String by) invitation,
});

class Coming extends ChangeNotifier {
  Coming(this.calendars, {required this.telling}) {
    _heard = calendars.moved.listen((_) => _soon(const Duration(seconds: 1)));
    calendars.addListener(_listed);
    calendars.names.addListener(_named);
  }

  final Calendars calendars;
  Telling telling;

  Host get _host => calendars.host;

  /// How far ahead it looks: the longest reminder is four weeks before.
  static const _ahead = 60;

  /// Up to when all was told, on this device: what fell due while the page was
  /// shut is told late, but not once it is over a day old, nor of what has
  /// begun.
  static const _key = 'reminded';
  static const _latest = Duration(days: 1);
  static const _justNow = Duration(minutes: 5);

  /// A browser's timers go no further than 24 days, and a device may sleep.
  static const _longest = Duration(hours: 1);

  late final StreamSubscription<void> _heard;
  Timer? _reads;
  Timer? _tells;
  DateTime? _until;
  List<TimeView>? _times;
  final _known = <String>{};
  final _told = <String>{};
  bool _reading = false;
  bool _stale = false;
  bool _done = false;

  /// What one is invited to and has not answered, each once, the next first.
  List<TimeView> get unanswered => _unanswered;
  List<TimeView> _unanswered = const [];

  /// What the person is reminded of while they look at the page.
  List<TimeView> get reminded => _reminded;
  List<TimeView> _reminded = const [];

  /// They have read it.
  void dismiss(TimeView time) {
    _reminded = [
      for (final t in _reminded)
        if (t.key != time.key) t,
    ];
    notifyListeners();
  }

  void _listed() {
    if (_times == null && calendars.loaded) _soon(Duration.zero);
  }

  /// Whose calendars were read: who is here may be named later than that.
  String? _whose;

  void _named() {
    if (calendars.names.me?.id != _whose) _soon(Duration.zero);
  }

  void _soon(Duration wait) {
    if (_done) return;
    if (_reading) {
      _stale = true;
      return;
    }
    _reads?.cancel();
    _reads = Timer(wait, _read);
  }

  Future<void> _read() async {
    final me = calendars.names.me?.id;
    // Of nobody nothing is known, not even that there is nothing.
    if (_done || _reading || !calendars.loaded || me == null) return;
    _whose = me;
    _reading = true;
    _stale = false;
    var next = _longest;
    try {
      _until ??= await _kept();
      final today = calendars.today;
      final own = [
        for (final c in calendars.mine)
          if (c.owner == me) c.id,
      ];
      final times = own.isEmpty
          ? const <TimeView>[]
          : await calendars.client.between(
              today,
              today.plus(_ahead),
              zone: _host.zone,
              calendars: own,
            );
      if (_done) return;
      if (calendars.names.me?.id == me) {
        _take(times);
      } else {
        _stale = true;
      }
    } on BackendError {
      next = const Duration(minutes: 1);
    } finally {
      _reading = false;
    }
    if (_done) return;
    // What is changed is told of; this is for the days that go by.
    _soon(_stale ? const Duration(seconds: 1) : next);
  }

  Future<DateTime> _kept() async {
    final now = calendars.now();
    final first = now.subtract(_latest);
    final kept = int.tryParse(await _host.kept(_key) ?? '');
    if (kept == null) return now;
    final then = DateTime.fromMillisecondsSinceEpoch(kept);
    return then.isAfter(now)
        ? now
        : then.isBefore(first)
        ? first
        : then;
  }

  void _take(List<TimeView> times) {
    final first = _times == null;
    _times = times;
    final asked = <String, TimeView>{};
    final now = calendars.now();
    for (final time in times) {
      if (time.brief case final what?
          when what.invited && what.answer == null && time.end.isAfter(now)) {
        asked['${what.calendar}/${what.event}'] ??= time;
      }
    }
    for (final MapEntry(key: id, value: time) in asked.entries) {
      if (_known.add(id) && !first) unawaited(_invited(time));
    }
    _unanswered = [...asked.values];
    _host.badge(asked.length);
    // What is not on any more is not to be reminded of.
    final there = {for (final t in times) t.key: t};
    for (final key in [..._told]) {
      if (there.containsKey(key)) continue;
      _told.remove(key);
      _host.withdraw(key);
    }
    _reminded = [
      for (final t in _reminded)
        // Put off, it is reminded of again when it is time.
        if (there[t.key] case final now?
            when now.brief?.answer != Reply.no && !now.start.isAfter(t.start))
          now,
    ];
    _tell();
    notifyListeners();
  }

  Future<void> _invited(TimeView time) async {
    final [by] = await calendars.names.all([time.brief!.organiser]);
    if (!_done) _host.notify(telling.invitation(time, by));
  }

  /// When to remind of [time] next, of the moments after [_until].
  Iterable<DateTime> _moments(TimeView time) => [
    for (final before in time.brief?.remind ?? const <int>[])
      time.start.subtract(Duration(minutes: before)),
  ];

  void _tell() {
    _tells?.cancel();
    if (_done) return;
    final now = calendars.now();
    var wait = _longest;
    for (final time in _times ?? const <TimeView>[]) {
      if (time.brief?.answer == Reply.no) continue;
      for (final at in _moments(time)) {
        if (at.isAfter(now)) {
          final left = at.difference(now);
          if (left < wait) wait = left;
        } else if (at.isAfter(_until!) &&
            // At its own time it has begun just now.
            (time.start.isAfter(now) ||
                at == time.start && now.difference(at) < _justNow)) {
          _remind(time);
        }
      }
    }
    _until = now;
    unawaited(_host.keep(_key, '${now.millisecondsSinceEpoch}'));
    _tells = Timer(wait + const Duration(milliseconds: 50), _tell);
  }

  void _remind(TimeView time) {
    if (_host.seen.value) {
      if (_reminded.any((t) => t.key == time.key)) return;
      _reminded = [..._reminded, time];
      notifyListeners();
    } else {
      _told.add(time.key);
      _host.notify(telling.reminder(time));
    }
  }

  void stop() {
    if (_done) return;
    _done = true;
    _reads?.cancel();
    _tells?.cancel();
    unawaited(_heard.cancel());
    calendars.removeListener(_listed);
    calendars.names.removeListener(_named);
    dispose();
  }
}

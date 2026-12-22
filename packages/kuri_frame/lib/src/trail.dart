// Where the person is, and the way back: the browser's address and history,
// kept in step with the app shown, its place, and what lies open over it.

import 'dart:async';

import 'package:flutter/widgets.dart';

/// A place in one of the apps.
typedef Spot = ({String app, String place});

/// One stop of the browser's history: an address (`library/series/7`), and
/// how many pages and dialogs lay open over it.
typedef Stop = ({String at, int over});

abstract interface class BrowserHistory {
  Stop get now;
  void push(Stop stop);
  void replace(Stop stop);

  /// To the stop before; [moved] is told once it is there.
  void back();

  /// Told of each stop gone to by [back], by the browser's own buttons, or
  /// by an address typed in.
  set moved(void Function(Stop stop)? to);
}

/// A history where there is no browser.
class MemoryHistory implements BrowserHistory {
  MemoryHistory([String at = '']) : _stops = [(at: at, over: 0)];

  final List<Stop> _stops;
  int _at = 0;
  void Function(Stop stop)? _moved;

  /// Every stop there is, those ahead included.
  List<Stop> get stops => List.unmodifiable(_stops);

  @override
  Stop get now => _stops[_at];

  @override
  void push(Stop stop) {
    _stops
      ..removeRange(_at + 1, _stops.length)
      ..add(stop);
    _at++;
  }

  @override
  void replace(Stop stop) => _stops[_at] = stop;

  @override
  void back() => _go(-1);
  void forward() => _go(1);

  /// As a browser does it: later, and nowhere from the first or last stop.
  void _go(int by) => scheduleMicrotask(() {
    if (_at + by < 0 || _at + by >= _stops.length) return;
    _at += by;
    _moved?.call(now);
  });

  @override
  set moved(void Function(Stop stop)? to) => _moved = to;
}

/// What is shown says what the history should be, and [_sync] brings the
/// history to it, a step at a time: the browser goes back only later, and
/// what is done meanwhile waits for it.
class Trail extends ChangeNotifier {
  /// [has] says which apps there are; an address of any other leads to
  /// [start].
  Trail(this._history, {required this.start, required this.has}) {
    _at = _spot(_history.now.at);
    // What lay open before a reload does not any more.
    _there = _stop;
    _history
      ..replace(_there)
      ..moved = _moved;
  }

  final BrowserHistory _history;
  final String start;
  final bool Function(String app) has;

  /// The navigator whose pages and dialogs lie over the apps, watched by
  /// [observer].
  final navigator = GlobalKey<NavigatorState>();
  late final NavigatorObserver observer = _Over(this);

  late Spot _at;
  Spot get at => _at;

  int _over = 0;
  Stop get _stop => (at: '${_at.app}/${_at.place}', over: _over);

  /// The stop the browser is at.
  late Stop _there;

  /// The browser was sent back, and is not there yet.
  bool _returning = false;

  /// The place gone to since the last stop takes that stop's.
  bool _replacing = false;

  Spot _spot(String at) {
    final cut = at.indexOf('/');
    final app = cut < 0 ? at : at.substring(0, cut);
    return has(app)
        ? (app: app, place: cut < 0 ? '' : at.substring(cut + 1))
        : (app: start, place: '');
  }

  void go(Spot to, {bool replace = false}) {
    if (to == _at) return;
    _replacing = replace && (_replacing || _there.at == _stop.at);
    _at = to;
    _sync();
    notifyListeners();
  }

  /// As the browser's own.
  void back() => _history.back();

  void _opened() {
    _over++;
    _sync();
  }

  void _closed() {
    _over--;
    _sync();
  }

  void _sync() {
    if (_returning || _there == _stop) return;
    if (_there.over > _over) {
      _returning = true;
      _history.back();
      return;
    }
    if (_replacing && _there.over == _over) {
      _history.replace(_stop);
    } else {
      _history.push(_stop);
    }
    _replacing = false;
    _there = _stop;
  }

  void _moved(Stop stop) {
    _there = stop;
    if (_returning) {
      _returning = false;
      _sync();
    } else if (stop.over < _over) {
      unawaited(_close(stop));
    } else {
      _show(stop);
    }
  }

  void _show(Stop stop) {
    final before = _at;
    _at = _spot(stop.at);
    // Going forward does not open again what was closed.
    if (_there != _stop) _history.replace(_there = _stop);
    if (_at != before) notifyListeners();
  }

  /// The person went back with something open: that closes. If it will not,
  /// they stay, and the history gets its stop again.
  Future<void> _close(Stop stop) async {
    // Meanwhile nothing else moves the browser.
    _returning = true;
    while (_over > stop.over) {
      final before = _over;
      await navigator.currentState?.maybePop();
      if (_over >= before) break;
    }
    _returning = false;
    if (_over > stop.over) return _sync();
    _show(stop);
  }

  @override
  void dispose() {
    _history.moved = null;
    super.dispose();
  }
}

/// Counts what lies over the first page.
class _Over extends NavigatorObserver {
  _Over(this._trail);
  final Trail _trail;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _trail._opened();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _trail._closed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _trail._closed();
}

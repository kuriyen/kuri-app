import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

/// Who the dots are that the page names, asked of the shell as they turn up.
class Names extends ChangeNotifier {
  /// Who is here may be named later than what they are in is read.
  Names(this._who) {
    _changes = _who.changes.listen((_) => notifyListeners());
  }

  final Who _who;
  late final StreamSubscription<Dot?> _changes;
  final _known = <String, Dot>{};
  final _wanted = <String>{};
  final _asked = <String>{};
  Future<void>? _asking;
  bool _disposed = false;

  /// Null until it is known who. One that stands in for them until then has an
  /// id that no calendar knows.
  Dot? get me => switch (_who.me) {
    Dot(standsIn: true) => null,
    final me => me,
  };

  bool isMe(String id) => id == me?.id;

  /// Who [id] is; null until the shell has said.
  Dot? operator [](String id) {
    if (isMe(id)) return me;
    if (!_asked.contains(id)) {
      _wanted.add(id);
      _asking ??= Future.microtask(_ask);
    }
    return _known[id];
  }

  /// [id]'s name, an empty one until it is known.
  String of(String id) => this[id]?.name ?? '';

  Future<void> _ask() async {
    try {
      while (_wanted.isNotEmpty && !_disposed) {
        final ids = {..._wanted};
        _wanted.clear();
        _asked.addAll(ids);
        _known.addAll(await _who.named(ids));
        if (!_disposed) notifyListeners();
      }
    } finally {
      _asking = null;
    }
  }

  /// The names of [ids], once they are known.
  Future<List<String>> all(Iterable<String> ids) async {
    ids.forEach(of);
    while (_asking != null) {
      await _asking;
    }
    return [for (final id in ids) of(id)];
  }

  /// Asks for everyone again as they are next named.
  void again() => _asked.clear();

  /// Notes who [dots] are, as the shell said when it was asked whom one may
  /// reach.
  void note(Iterable<Dot> dots) {
    for (final dot in dots) {
      _known[dot.id] = dot;
      _asked.add(dot.id);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_changes.cancel());
    super.dispose();
  }
}

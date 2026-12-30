import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';

/// Who the dots are that the page names: those the notes' service says one may
/// share with, and of any other what the shell says.
class Names extends ChangeNotifier {
  Names(this._who) {
    _changes = _who.changes.listen((_) => notifyListeners());
  }

  final Who _who;
  late final StreamSubscription<Dot?> _changes;
  final _known = <String, Dot>{};
  final _wanted = <String>{};
  final _asked = <String>{};
  Dot? _me;
  Future<void>? _asking;
  bool _disposed = false;

  /// The shell may not know who is here until the home's chat has said, and a
  /// home need not have one: the notes' service knows whom it answers. Null
  /// until either has said.
  Dot? get me =>
      _me ??
      switch (_who.me) {
        Dot(standsIn: true) => null,
        final me => me,
      };

  bool isMe(String id) => id == me?.id;

  /// Who [id] is; null until the shell has said.
  Dot? operator [](String id) {
    if (isMe(id)) return me;
    if (!_known.containsKey(id) && !_asked.contains(id)) {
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
        final named = await _who.named(ids);
        // The service may have said meanwhile who they are.
        for (final MapEntry(:key, :value) in named.entries) {
          _known.putIfAbsent(key, () => value);
        }
        if (!_disposed) notifyListeners();
      }
    } finally {
      _asking = null;
    }
  }

  /// Notes who is here and whom they may share with, as the service says it
  /// now. Anyone else is asked for again as they are next named.
  void know(People people) {
    if (_disposed) return;
    _me = people.me;
    _known
      ..clear()
      ..addAll({for (final dot in people.others) dot.id: dot});
    _asked.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_changes.cancel());
    super.dispose();
  }
}

// Who is here, as the home's chat says it: the one asking, and the people and
// agents they may reach.

import 'dart:async';

import 'package:kuri_shell/kuri_shell.dart';

class HomeWho implements Who {
  HomeWho._(this._backend, this._me, this._gone, this.again);

  /// Asks [backend] who is here, waiting [patience] at most.
  ///
  /// A home whose chat does not answer them, one that has none or a pairing
  /// that does not include it, still has its other services: then who is here
  /// is [paired], which stands in for whoever this device was paired for, and
  /// nobody else is known until the chat answers. So it is too where nothing answers at all:
  /// over Kuri Link a home that never had a chat looks like one out of reach,
  /// and only another of its services tells the two apart.
  ///
  /// [gone] is what someone nobody knows any more is called. The home is
  /// asked again for a dot it did not name, once in [again] at most.
  static Future<HomeWho> ask(
    Backend backend, {
    required Dot paired,
    required String gone,
    Duration again = const Duration(seconds: 30),
    Duration patience = const Duration(seconds: 5),
  }) async {
    assert(paired.standsIn, 'the home has not named them');
    final who = HomeWho._(backend, paired, gone, again);
    await who
        ._ask()
        .catchError((Object _) {}, test: (e) => e is BackendError)
        .timeout(patience, onTimeout: () {});
    return who;
  }

  final Backend _backend;
  final String _gone;
  final Duration again;

  Dot _me;
  Map<String, Dot> _others = const {};
  Future<void>? _asking;
  final _asked = Stopwatch();
  final _changes = StreamController<Dot?>.broadcast();

  /// Whether the home's chat ever said who is here.
  bool get answered => _answered;
  bool _answered = false;

  /// Whether it did when it was asked last.
  bool _heard = false;

  @override
  Dot get me => _me;

  @override
  Stream<Dot?> get changes => Stream.multi((to) {
    to.add(_me);
    to.addStream(_changes.stream).whenComplete(to.close);
  });

  /// Once for all who ask while the answer is on its way.
  Future<void> _ask() => _asking ??= _people().whenComplete(() {
    _asking = null;
    _asked
      ..reset()
      ..start();
  });

  Future<void> _people() async {
    _heard = false;
    final (Dot me, List<Dot> others) = switch (await _backend.call(
      'chat/1',
      'chat.people',
    )) {
      {
        'me': final me,
        'people': final List<Object?> people,
        'agents': final List<Object?> agents,
      } =>
        (_dot(me), [...people.map(_dot), ...agents.map(_agent)]),
      _ => throw _bad,
    };
    _answered = _heard = true;
    _others = {for (final dot in others) dot.id: dot};
    if (me == _me) return;
    _me = me;
    _changes.add(me);
  }

  static const _bad = BackendError('bad_answer', message: 'chat.people');

  /// `{dot, display?}`. In a home, a dot's id is the name it was given.
  static Dot _dot(Object? said) => switch (said) {
    {'dot': final String id} => Dot(id: id, name: _called(said, id)),
    _ => throw _bad,
  };

  /// `{dot, display?, for}`: an agent is someone's.
  static Dot _agent(Object? said) => switch (said) {
    {'dot': final String id, 'for': final String whose} => Dot(
      id: id,
      name: _called(said, id),
      kind: DotKind.agent,
      agentOf: whose,
    ),
    _ => throw _bad,
  };

  static String _called(Map<Object?, Object?> said, String id) =>
      switch (said['display']) {
        final String display => display,
        _ => id,
      };

  /// Every service of the home refuses for itself what the one asking may not
  /// do, and says why.
  @override
  bool may(String action, {String? on}) => true;

  Dot? _known(String id) => id == _me.id ? _me : _others[id];

  @override
  Future<Map<String, Dot>> named(Iterable<String> ids) async {
    final all = ids.toSet();
    if (all.any((id) => _known(id) == null) &&
        (_asking != null || !_asked.isRunning || _asked.elapsed >= again)) {
      try {
        await _ask();
      } on BackendError {
        // Those known before are still named.
      }
    }
    return {
      for (final id in all)
        id: _known(id) ?? Dot(id: id, name: _gone, gone: _heard),
    };
  }

  @override
  Future<({List<Dot> dots, String? next, bool more})> reachable(
    String query, {
    String? cursor,
  }) async {
    await _ask();
    final q = query.trim().toLowerCase();
    return (
      dots: [
        for (final dot in _others.values)
          if (dot.name.toLowerCase().contains(q) ||
              dot.id.toLowerCase().contains(q))
            dot,
      ],
      next: null,
      // The home names everyone who lives there.
      more: false,
    );
  }

  void dispose() => _changes.close();
}

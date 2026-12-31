// Who is here, as a service of the home says it, most often its chat: the one
// asking, and the people and agents they may reach.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

/// [app], which is told who is here by [method] of [contract], its own service.
/// Each service of a home says whom one may reach by it, and says so to
/// somebody who has not the chat too.
///
/// [known] hears who it is before the app does: what that keeps is theirs.
KuriApp namedBy(
  KuriApp app,
  String contract,
  String method, {
  String gone = 'Someone who left',
  void Function(Host host, Dot me)? known,
}) => KuriApp(
  id: app.id,
  names: app.names,
  icon: app.icon,
  contracts: {...app.contracts, contract},
  outside: app.outside,
  small: app.small,
  settings: app.settings,
  start: (shell) {
    final who = HomeWho.of(
      shell,
      contract,
      method,
      gone: gone,
      known: (me) => known?.call(shell.host, me),
    );
    return _Named(
      app.start(Shell(who: who, backend: shell.backend, host: shell.host)),
      who,
    );
  },
);

class _Named extends Running {
  _Named(this._app, this._who);
  final Running _app;
  final HomeWho _who;

  @override
  Widget page(BuildContext context) => _app.page(context);
  @override
  Widget small(BuildContext context) => _app.small(context);
  @override
  Widget settings(BuildContext context) => _app.settings(context);
  @override
  bool get loses => _app.loses;
  @override
  Future<bool> settle() => _app.settle();

  @override
  void stop() {
    _app.stop();
    _who.dispose();
  }
}

class HomeWho implements Who {
  HomeWho._(this._backend, this._me, this._gone, this.again)
    : _contract = 'chat/1',
      _method = 'chat.people',
      _house = null,
      _known = null;

  /// As [method] of [contract] says it, for an app of [shell]. Until it does,
  /// who is here is whom the shell says, and one that the service does not
  /// name is asked of the shell.
  HomeWho.of(
    Shell shell,
    String contract,
    String method, {
    required String gone,
    void Function(Dot me)? known,
    this.again = const Duration(seconds: 30),
  }) : _backend = shell.backend,
       _known = known,
       _contract = contract,
       _method = method,
       _gone = gone,
       _house = shell.who,
       _me = shell.who.me! {
    _housed = shell.who.changes.listen((dot) {
      if (!_answered && dot != null) _become(dot);
    });
    unawaited(_untilSaid());
  }

  /// Asks until there is an answer, or a refusal.
  Future<void> _untilSaid() async {
    while (!_changes.isClosed && !_answered) {
      try {
        await _ask();
      } on BackendError catch (e) {
        if (!e.offline || _changes.isClosed) return;
        final waited = Completer<void>();
        _wait = Timer(again, waited.complete);
        await waited.future;
      }
    }
  }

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
        .catchError(
          (Object e) => who._refused = (e as BackendError).code == 'denied',
          test: (e) => e is BackendError,
        )
        .timeout(patience, onTimeout: () {});
    return who;
  }

  final Backend _backend;
  final void Function(Dot me)? _known;
  final String _contract, _method;

  /// Who else knows people here.
  final Who? _house;
  StreamSubscription<Dot?>? _housed;
  Timer? _wait;

  final String _gone;
  final Duration again;

  Dot _me;
  Map<String, Dot> _others = const {};
  Future<void>? _asking;
  final _asked = Stopwatch();
  final _changes = StreamController<Dot?>.broadcast();

  /// Whether the service ever said who is here.
  bool get answered => _answered;
  bool _answered = false;

  /// Whether it answered [ask] that this page may not ask it.
  bool get refused => _refused;
  bool _refused = false;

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
      _contract,
      _method,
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
    _become(me);
  }

  void _become(Dot me) {
    if (me == _me || _changes.isClosed) return;
    _me = me;
    _known?.call(me);
    _changes.add(me);
  }

  static const _bad = BackendError('bad_answer', message: 'not who is here');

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

  /// Those of [ids] that are known here, once it was asked.
  Future<Map<String, Dot>> _knownOf(Set<String> ids) async {
    await named(ids);
    return {for (final id in ids) id: ?_find(id)};
  }

  Dot? _find(String id) => id == _me.id ? _me : _others[id];

  @override
  Future<Map<String, Dot>> named(Iterable<String> ids) async {
    final all = ids.toSet();
    if (all.any((id) => _find(id) == null) &&
        (_asking != null || !_asked.isRunning || _asked.elapsed >= again)) {
      try {
        await _ask();
      } on BackendError {
        // Those known before are still named.
      }
    }
    // Someone of the home who has not this service.
    final rest = {
      for (final id in all)
        if (_find(id) == null) id,
    };
    final known = switch (_house) {
      final HomeWho house when rest.isNotEmpty => await house._knownOf(rest),
      _ => const <String, Dot>{},
    };
    return {
      for (final id in all)
        id: _find(id) ?? known[id] ?? Dot(id: id, name: _gone, gone: _heard),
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

  void dispose() {
    _wait?.cancel();
    unawaited(_housed?.cancel());
    unawaited(_changes.close());
  }
}

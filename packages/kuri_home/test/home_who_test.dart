import 'dart:async';
import 'dart:io';

import 'package:cbor/simple.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/home_who.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

const _paired = Dot(id: 'paired', name: '', standsIn: true);

Map<String, Object?> _people(String me, {List<String> with_ = const []}) => {
  'me': {'dot': me, 'display': 'Ann'},
  'people': [
    for (final p in with_) {'dot': p, 'display': null},
  ],
  'agents': [
    {'dot': 'helper', 'display': 'The helper', 'for': 'ann'},
  ],
};

/// Answers `chat.people` with whatever [now] is, or throws it.
class _Chat {
  _Chat(this.now) {
    backend.on('chat/1', 'chat.people', (args) {
      expect(args, isNull);
      final answer = now;
      if (answer is Exception) throw answer;
      return answer;
    });
  }

  final backend = FakeBackend();
  Object now;
  int get asked => backend.calls.length;
}

/// Answers when it does.
class _Slow implements Backend {
  _Slow(this.answer);
  final Future<Object?> answer;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) =>
      answer;

  @override
  Object? noSuchMethod(Invocation _) => throw UnimplementedError();
}

Future<HomeWho> _ask(_Chat chat, {Duration again = Duration.zero}) =>
    HomeWho.ask(
      chat.backend,
      paired: _paired,
      gone: 'Someone who left',
      again: again,
    );

void main() {
  test('reads what a home says', () async {
    // The home's own sample: `samples/chat/people.reply.cbor` of kuri-dot.
    final said = File('test/golden/chat_people.cbor').readAsBytesSync();
    final who = await _ask(_Chat(cbor.decode(said)!));
    expect(who.me, const Dot(id: 'ana', name: '安娜'));
    expect((await who.reachable('')).dots, const [
      Dot(id: 'bo', name: 'bo'),
      Dot(id: 'cy', name: 'cy'),
      Dot(id: 'helper', name: '小幫手', kind: DotKind.agent, agentOf: 'ana'),
    ]);
  });

  test('says who is here and whom they may reach', () async {
    final who = await _ask(_Chat(_people('ann', with_: ['bo'])));
    expect(who.answered, isTrue);
    expect(who.me, const Dot(id: 'ann', name: 'Ann'));
    expect((await who.reachable('')).dots, const [
      Dot(id: 'bo', name: 'bo'),
      Dot(
        id: 'helper',
        name: 'The helper',
        kind: DotKind.agent,
        agentOf: 'ann',
      ),
    ]);
    expect((await who.reachable(' HELP')).dots.single.id, 'helper');
    expect((await who.reachable('ann')).dots, isEmpty);
  });

  test('is whoever was paired where chat does not say', () async {
    // A home that never had a chat is not told from one out of reach.
    for (final code in [
      'denied',
      'no_such_method',
      'unavailable',
      'unreachable',
    ]) {
      final who = await _ask(_Chat(BackendError(code, offline: true)));
      expect(who.me, _paired, reason: code);
      expect(who.answered, isFalse, reason: code);
    }
    expect((await _ask(_Chat(const {'me': 7}))).me, _paired);
  });

  test('does not wait long for a chat that says nothing', () {
    fakeAsync((time) {
      final answer = Completer<Object?>();
      HomeWho? who;
      HomeWho.ask(
        _Slow(answer.future),
        paired: _paired,
        gone: 'Someone who left',
      ).then((w) => who = w);
      time.elapse(const Duration(seconds: 4));
      expect(who, isNull);
      time.elapse(const Duration(seconds: 1));
      expect(who!.me, _paired);
      final heard = <String?>[];
      who!.changes.listen((dot) => heard.add(dot?.id));
      answer.complete(_people('ann'));
      time.flushMicrotasks();
      expect(heard, [_paired.id, 'ann'], reason: 'told once it does');
    });
  });

  test('tells who is here now, and when that changes', () async {
    final chat = _Chat(const BackendError('unavailable', offline: true));
    final who = await _ask(chat);
    final heard = <String?>[];
    who.changes.listen((dot) => heard.add(dot?.id));
    await pumpEventQueue();
    chat.now = _people('ann');
    await who.named(['bo']);
    await who.named(['bo']);
    await pumpEventQueue();
    expect(heard, ['paired', 'ann']);
  });

  test('asks again for someone new, and names those who left', () async {
    final chat = _Chat(_people('ann'));
    final who = await _ask(chat);
    chat.now = _people('ann', with_: ['bo']);
    expect((await who.named(['ann', 'bo', 'cy'])).values.map((d) => d.name), [
      'Ann',
      'bo',
      'Someone who left',
    ]);
    expect(chat.asked, 2);
    await who.named(['ann', 'bo']);
    expect(chat.asked, 2, reason: 'all known');

    chat.now = const BackendError('unreachable', offline: true);
    final late = await who.named(['bo', 'cy']);
    expect(late['bo']!.name, 'bo');
  });

  test('says that someone is gone only when the chat has said so', () async {
    final chat = _Chat(const BackendError('unavailable', offline: true));
    final who = await _ask(chat);
    Future<bool> gone(String id) async => (await who.named([id]))[id]!.gone;
    expect(await gone('cy'), isFalse, reason: 'nobody was asked');
    chat.now = _people('ann', with_: ['bo']);
    expect(await gone('cy'), isTrue);
    expect(await gone('bo'), isFalse);
    chat.now = const BackendError('unreachable', offline: true);
    expect(await gone('di'), isFalse, reason: 'it did not answer this time');
  });

  test('does not ask for each of many who left', () async {
    final chat = _Chat(_people('ann'));
    final who = await _ask(chat, again: const Duration(minutes: 1));
    await who.named(['cy']);
    await who.named(['di']);
    expect(chat.asked, 1);
  });

  group('for an app with a service of its own', () {
    late FakeBackend backend;
    late Object chat, own;
    setUp(() {
      backend = FakeBackend();
      for (final (contract, method, answer) in [
        ('chat/1', 'chat.people', () => chat),
        ('calendar/1', 'calendar.people', () => own),
      ]) {
        backend.on(contract, method, (_) {
          final now = answer();
          if (now is Exception) throw now;
          return now;
        });
      }
    });

    /// What an app is given by a shell that asks the chat.
    Future<(HomeWho, Running)> start() async {
      final home = await HomeWho.ask(
        backend,
        paired: _paired,
        gone: 'Someone who left',
        again: Duration.zero,
      );
      late Shell given;
      final running = namedBy(
        KuriApp(
          id: 'calendar',
          names: const {'en': 'Calendar'},
          icon: const IconData(0),
          contracts: const {'calendar/1'},
          start: (shell) {
            given = shell;
            return _Still();
          },
        ),
        'calendar/1',
        'calendar.people',
      ).start(Shell(who: home, backend: backend, host: FakeHost()));
      return (given.who as HomeWho, running);
    }

    test('it says who is here where there is no chat', () async {
      chat = const BackendError('denied');
      own = _people('ann', with_: ['bo']);
      final (who, running) = await start();
      final heard = <String?>[];
      who.changes.listen((dot) => heard.add(dot?.id));
      await pumpEventQueue();
      expect(heard.last, 'ann');
      expect(who.me.standsIn, isFalse);
      expect((await who.reachable('b')).dots.single.id, 'bo');
      expect((await who.named(['cy']))['cy']!.gone, isTrue);
      running.stop();
    });

    test('who it is, is known before the app hears of it', () async {
      chat = const BackendError('denied');
      own = _people('ann');
      final keeps = <String>[];
      final host = FakeHost();
      final home = await HomeWho.ask(backend, paired: _paired, gone: 'gone');
      namedBy(
        KuriApp(
          id: 'calendar',
          names: const {'en': 'Calendar'},
          icon: const IconData(0),
          contracts: const {'calendar/1'},
          start: (shell) {
            shell.who.changes.listen((dot) => keeps.add('told ${dot!.id}'));
            return _Still();
          },
        ),
        'calendar/1',
        'calendar.people',
        known: (at, me) {
          expect(at, same(host));
          keeps.add('known ${me.id}');
        },
      ).start(Shell(who: home, backend: backend, host: host));
      await pumpEventQueue();
      expect(keeps, containsAllInOrder(['known ann', 'told ann']));
      expect(keeps.where((k) => k.endsWith('ann')), hasLength(2));
    });

    test('it says whom one reaches, and the chat names others', () async {
      chat = _people('ann', with_: ['bo', 'cy']);
      own = _people('ann', with_: ['bo']);
      final (who, running) = await start();
      expect(who.me.id, 'ann', reason: 'as the shell says, until it answers');
      expect((await who.reachable('cy')).dots, isEmpty);
      final named = await who.named(['bo', 'cy', 'di']);
      expect(named.values.map((d) => (d.name, d.gone)), [
        ('bo', false),
        ('cy', false),
        ('Someone who left', true),
      ]);
      running.stop();
    });

    test('it is asked again until it is reached', () {
      fakeAsync((time) {
        chat = const BackendError('denied');
        own = const BackendError('unreachable', offline: true);
        HomeWho? who;
        Running? running;
        start().then((all) => (who, running) = all);
        time.elapse(const Duration(seconds: 40));
        expect(who!.me, _paired);
        own = _people('ann');
        time.elapse(const Duration(seconds: 30));
        expect(who!.me.id, 'ann');
        final asked = backend.calls.length;
        time.elapse(const Duration(minutes: 5));
        expect(backend.calls, hasLength(asked));
        running!.stop();
      });
    });

    test('stopped, it is asked no more', () {
      fakeAsync((time) {
        chat = own = const BackendError('unreachable', offline: true);
        Running? running;
        start().then((all) => running = all.$2);
        // It failed, and waits to ask again.
        time.elapse(const Duration(seconds: 1));
        running!.stop();
        expect(time.nonPeriodicTimerCount, 0);
        final asked = backend.calls.length;
        time.elapse(const Duration(minutes: 5));
        expect(backend.calls, hasLength(asked));
      });
    });
  });
}

class _Still extends Running {
  @override
  Widget page(BuildContext context) => const SizedBox();
}

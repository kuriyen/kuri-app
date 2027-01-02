// The shell around apps made for the test: what kuri_shell promises an app,
// held to here.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_frame/kuri_frame.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

const _ann = Dot(id: 'ann', name: 'Ann');
const _bo = Dot(id: 'bo', name: 'Bo');

/// An app that says where it is, and what it was given.
class _Probe extends Running {
  _Probe(this.id, this.shell);
  final String id;
  final Shell shell;
  int built = 0;
  bool stopped = false;
  bool unsaved = false;
  int settled = 0;

  @override
  bool get loses => unsaved;
  @override
  Future<bool> settle() {
    settled++;
    return super.settle();
  }

  @override
  void stop() => stopped = true;
  @override
  Widget page(BuildContext context) {
    built++;
    return ValueListenableBuilder(
      valueListenable: shell.host.place,
      builder: (_, place, _) => Text('$id at "$place"'),
    );
  }

  @override
  Widget settings(BuildContext context) => Text('settings of $id');
}

class _World {
  _World({
    String at = '',
    Dot? me = _ann,
    this.settings = true,
    this.unlisted = const {},
  }) : device = MemoryDevice(at: at),
       who = FakeWho(me);

  final MemoryDevice device;
  final FakeWho who;
  final bool settings;
  final Set<String> unlisted;
  final exit = ShellExit();
  final backends = <String, FakeBackend>{};
  final started = <_Probe>[];

  _Probe of(String id) => started.lastWhere((p) => p.id == id);

  KuriApp _app(String id) => KuriApp(
    id: id,
    names: {'en': id.toUpperCase()},
    icon: Icons.circle,
    contracts: {'$id/1'},
    outside: const {'https://pictures.example'},
    settings: settings && id == 'chat',
    start: (shell) {
      final app = _Probe(id, shell);
      started.add(app);
      return app;
    },
  );

  late final apps = <Entry>[
    _app('library'),
    _app('chat'),
    const Elsewhere(
      id: 'studio',
      names: {'en': 'STUDIO'},
      icon: Icons.open_in_new,
    ),
    const Elsewhere(id: 'gone', names: {'en': 'GONE'}, icon: Icons.open_in_new),
  ];

  late final trail = trailOf(
    apps,
    device,
    start: 'library',
    settings: settings,
  );

  Future<void> show(WidgetTester tester, {double width = 1000}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    addTearDown(who.dispose);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: trail.navigator,
        navigatorObservers: [trail.observer],
        home: Scaffold(
          body: HomeShell(
            apps: apps,
            who: who,
            backend: (me) => backends[me.id] = FakeBackend(),
            device: device,
            trail: trail,
            addresses: {'studio': Uri.parse('https://studio.example/')},
            settings: settings ? (_) => const Text('the shell\'s own') : null,
            unlisted: unlisted,
            exit: exit,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('the apps are tabs, and one elsewhere only where the home has '
      'it', (tester) async {
    final w = _World();
    await w.show(tester);
    for (final name in ['LIBRARY', 'CHAT', 'STUDIO', 'Settings']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('GONE'), findsNothing);
    expect(find.text('library at ""'), findsOneWidget);
    expect(w.of('chat').built, 0, reason: 'started, and not yet shown');

    await tester.tap(find.text('CHAT'));
    await tester.pumpAndSettle();
    expect(find.text('chat at ""'), findsOneWidget);
    expect(find.text('library at ""'), findsNothing);
    expect(w.device.history.now.at, 'chat/');
  });

  testWidgets('one elsewhere is opened there, at a place that only points', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    await tester.tap(find.text('STUDIO'));
    await tester.pumpAndSettle();
    expect(find.text('library at ""'), findsOneWidget);
    final host = w.of('library').shell.host;
    expect(await host.open('studio', 'c/7'), isTrue);
    expect(await host.open('gone'), isFalse);
    expect(await host.open('nothing'), isFalse);
    expect(w.device.opened.map((u) => '$u'), [
      'https://studio.example/',
      'https://studio.example/#/c/7',
    ]);
    // What follows the `#` without a `/` is a pairing ticket to a page of the
    // home.
    await host.open('studio', 'KURI-LINK:ABC');
    expect(w.device.opened.last.fragment, '/KURI-LINK:ABC');
    expect(
      [host.has('chat'), host.has('studio'), host.has('gone')],
      [true, true, false],
    );
  });

  testWidgets('each app has its own place, and is found where it was left', (
    tester,
  ) async {
    final w = _World(at: 'chat/c/7');
    await w.show(tester);
    expect(find.text('chat at "c/7"'), findsOneWidget);
    w.of('chat').shell.host.go('c/8');
    await tester.pumpAndSettle();
    await tester.tap(find.text('LIBRARY'));
    await tester.pumpAndSettle();
    expect(find.text('library at ""'), findsOneWidget);
    await tester.tap(find.text('CHAT'));
    await tester.pumpAndSettle();
    expect(find.text('chat at "c/8"'), findsOneWidget);

    w.device.history.back();
    await tester.pumpAndSettle();
    w.of('library').shell.host.back();
    await tester.pumpAndSettle();
    expect(find.text('chat at "c/8"'), findsOneWidget);
    w.of('chat').shell.host.back();
    await tester.pumpAndSettle();
    expect(find.text('chat at "c/7"'), findsOneWidget);
  });

  testWidgets('one app opens another at a place', (tester) async {
    final w = _World();
    await w.show(tester);
    expect(await w.of('library').shell.host.open('chat', 'c/9'), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('chat at "c/9"'), findsOneWidget);
  });

  testWidgets('an app knows which clocks the device goes by', (tester) async {
    final w = _World();
    await w.show(tester);
    final host = w.of('chat').shell.host;
    expect(host.zone, 'UTC');
    w.device.zone = 'Asia/Shanghai';
    expect(host.zone, 'Asia/Shanghai');
  });

  testWidgets('a visit without an address begins where the last one ended', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    await tester.tap(find.text('CHAT'));
    await tester.pumpAndSettle();
    final next = MemoryDevice()..texts.addAll(w.device.texts);
    expect(trailOf(w.apps, next, start: 'library').at.app, 'chat');
    final other = MemoryDevice(at: 'library/x')..texts.addAll(w.device.texts);
    expect(trailOf(w.apps, other, start: 'library').at.app, 'library');
  });

  testWidgets('an app\'s state outlives the shell\'s change of shape', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    expect(find.byType(NavigationRail), findsOneWidget);
    final page = tester.element(find.text('library at ""'));
    tester.view.physicalSize = const Size(400, 700);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.element(find.text('library at ""')), same(page));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs that have no room under the page are a press away', (
    tester,
  ) async {
    final w = _World();
    // Room for three, and there are four.
    await w.show(tester, width: 200);
    expect(find.text('LIBRARY'), findsOneWidget);
    expect(find.text('CHAT'), findsOneWidget);
    expect(find.text('STUDIO'), findsNothing);
    expect(find.text('Settings'), findsNothing);
    int selected() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    expect(selected(), 0);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('STUDIO'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('the shell\'s own'), findsOneWidget);
    expect(selected(), 2);
    // Closed without a choice, one stays where one was.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, 20));
    await tester.pumpAndSettle();
    expect(find.text('the shell\'s own'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('CHAT'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('chat at ""'), findsOneWidget);
    expect(selected(), 1);
    w.device.history.back();
    await tester.pumpAndSettle();
    expect(find.text('the shell\'s own'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what waits in an app without a tab is on the last', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester, width: 128);
    w.of('library').shell.host.badge(1);
    expect(w.started.map((p) => p.id), contains('chat'));
    w.of('chat').shell.host.badge(3);
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsNWidgets(2));
    await tester.tap(find.text('CHAT'));
    await tester.pumpAndSettle();
    expect(find.text('chat at ""'), findsOneWidget);
  });

  testWidgets('the sheet of the others goes with whoever opened it', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester, width: 128);
    Future<void> more() async {
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    }

    await more();
    w.who.sign(_bo);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await more();
    // And with the shell itself.
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: w.trail.navigator,
        navigatorObservers: [w.trail.observer],
        home: const Text('elsewhere'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HomeShell), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('and with nobody there, there is none', (tester) async {
    final w = _World();
    await w.show(tester, width: 128);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    w.who.sign(null);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('tabs beside a low page can be gone through', (tester) async {
    final w = _World();
    await w.show(tester);
    tester.view.physicalSize = const Size(1000, 180);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Settings'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('the shell\'s own'), findsOneWidget);
  });

  testWidgets('an app calls the contracts it said, and no other', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    w.backends['ann']!
      ..on('chat/1', 'get', (_) => 'yes')
      ..on('library/1', 'get', (_) => 'yes');
    final chat = w.of('chat').shell.backend;
    expect(await chat.call('chat/1', 'get'), 'yes');
    final undeclared = throwsA(
      isA<BackendError>().having((e) => e.code, 'code', 'undeclared'),
    );
    await expectLater(chat.call('library/1', 'get'), undeclared);
    expect(() => chat.open('library/1', 'follow'), undeclared);
    await expectLater(chat.download('library/1', 'x'), undeclared);
    expect(w.backends['ann']!.calls, ['chat/1 get']);
  });

  testWidgets('an app reads from outside where it said, and nowhere else', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    w.device.answer = const Fetched(200, 'a picture');
    final host = w.of('chat').shell.host;
    final there = Uri.parse('https://pictures.example/1');
    expect((await host.fetch(there)).body, 'a picture');
    for (final other in [
      'https://pictures.example:8443/1',
      'http://pictures.example/1',
      'https://elsewhere.example/1',
    ]) {
      await expectLater(
        host.fetch(Uri.parse(other)),
        throwsA(isA<BackendError>()),
        reason: other,
      );
    }
  });

  testWidgets('seen is the app in front, while the page is', (tester) async {
    final w = _World();
    await w.show(tester);
    List<bool> seen() => [
      for (final id in ['library', 'chat']) w.of(id).shell.host.seen.value,
    ];
    expect(seen(), [true, false]);
    await tester.tap(find.text('CHAT'));
    await tester.pumpAndSettle();
    expect(seen(), [false, true]);
    w.device.visible.value = false;
    expect(seen(), [false, false]);
    w.device.visible.value = true;
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(seen(), [false, false]);
  });

  testWidgets('a notice leads to its place, and is not shown to one who '
      'looks', (tester) async {
    final w = _World();
    await w.show(tester);
    final host = w.of('chat').shell.host;
    host.notify(const Notice(id: 'c/7', title: 'Bo', body: 'hi', place: 'c/7'));
    await tester.pumpAndSettle();
    expect(find.text('hi'), findsOneWidget);
    host.notify(
      const Notice(id: 'c/7', title: 'Bo', body: 'are you there', place: 'c/7'),
    );
    await tester.pumpAndSettle();
    expect(find.text('hi'), findsNothing);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('chat at "c/7"'), findsOneWidget);
    expect(find.text('are you there'), findsNothing);

    host.notify(const Notice(id: 'c/8', title: 'Bo', body: 'seen already'));
    await tester.pumpAndSettle();
    expect(find.text('seen already'), findsNothing);
  });

  testWidgets('a notice is taken back, or goes once the app is looked at', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    final host = w.of('chat').shell.host
      ..notify(const Notice(id: 'a', title: 'read elsewhere'));
    await tester.pumpAndSettle();
    host.withdraw('a');
    await tester.pumpAndSettle();
    expect(find.text('read elsewhere'), findsNothing);

    host.notify(const Notice(id: 'b', title: 'new'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CHAT'));
    await tester.pumpAndSettle();
    expect(find.text('new'), findsNothing);
  });

  testWidgets('a notice goes by itself, and lets the next be seen', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    w.of('chat').shell.host
      ..notify(const Notice(id: 'a', title: 'first'))
      ..notify(const Notice(id: 'b', title: 'second'));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsNothing);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
  });

  testWidgets('a notice waits for who is not looking', (tester) async {
    final w = _World();
    await w.show(tester);
    w.device.visible.value = false;
    w.of('chat').shell.host
      ..notify(const Notice(id: 'a', title: 'first'))
      ..notify(const Notice(id: 'b', title: 'second'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(hours: 1));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    // Looked at for a moment, and again: it has all its time then.
    w.device.visible.value = true;
    await tester.pump(const Duration(seconds: 5));
    w.device.visible.value = false;
    await tester.pump(const Duration(hours: 1));
    w.device.visible.value = true;
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('first'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    w.of('chat').shell.host.withdraw('b');
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
  });

  testWidgets('a notice that waits is changed and taken back where it is', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    final host = w.of('chat').shell.host
      ..notify(const Notice(id: 'a', title: 'first'))
      ..notify(const Notice(id: 'b', title: 'second'))
      ..notify(const Notice(id: 'c', title: 'third'));
    await tester.pumpAndSettle();
    host
      ..withdraw('b')
      ..notify(const Notice(id: 'c', title: 'third, newer'));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    // The one in front is changed there, before those that wait.
    host.notify(const Notice(id: 'a', title: 'first, newer'));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    expect(find.text('first, newer'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('third, newer'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a notice has its time after what an app says', (tester) async {
    final w = _World();
    await w.show(tester);
    final host = w.of('chat').shell.host;
    void say() => ScaffoldMessenger.of(tester.element(find.byType(HomeShell)))
        .showSnackBar(
          const SnackBar(
            content: Text('removed'),
            duration: Duration(seconds: 7),
          ),
        );
    say();
    await tester.pumpAndSettle();
    host.notify(const Notice(id: 'a', title: 'first'));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);

    // Taken back or said anew behind it, that stays until its own time is over.
    say();
    await tester.pumpAndSettle();
    host
      ..notify(const Notice(id: 'a', title: 'first'))
      ..notify(const Notice(id: 'a', title: 'first, newer'))
      ..notify(const Notice(id: 'b', title: 'second'));
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('removed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    expect(find.text('first, newer'), findsOneWidget);
    say();
    host.withdraw('a');
    await tester.pumpAndSettle();
    expect(find.text('removed'), findsOneWidget);
    host.withdraw('b');
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('removed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the next one sees no notice of the one before', (tester) async {
    final w = _World();
    await w.show(tester);
    ScaffoldMessenger.of(tester.element(find.byType(HomeShell))).showSnackBar(
      const SnackBar(content: Text('removed'), duration: Duration(seconds: 5)),
    );
    await tester.pumpAndSettle();
    w.of('chat').shell.host
      ..notify(const Notice(id: 'a', title: 'of Ann'))
      ..notify(const Notice(id: 'b', title: 'of Ann too'));
    w.who.sign(_bo);
    await tester.pump();
    w.of('chat').shell.host.notify(const Notice(id: 'a', title: 'of Bo'));
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('of Ann'), findsNothing);
    }
    expect(find.text('removed'), findsNothing);
    expect(find.text('of Bo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a notice stays for who hears the page', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final w = _World();
    await w.show(tester);
    w.of('chat').shell.host.notify(const Notice(id: 'a', title: 'first'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    w.of('chat').shell.host.withdraw('a');
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
  });

  testWidgets('a count stands beside the app\'s name', (tester) async {
    final w = _World();
    await w.show(tester);
    w.of('chat').shell.host.badge(3);
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    w.of('chat').shell.host.badge(0);
    await tester.pumpAndSettle();
    expect(find.text('0'), findsNothing);
  });

  testWidgets('what an app keeps is its own, for one account', (tester) async {
    final w = _World();
    await w.show(tester);
    final chat = w.of('chat').shell.host;
    await chat.keep('draft/1', 'half');
    expect(await chat.kept('draft/1'), 'half');
    expect(await w.of('library').shell.host.kept('draft/1'), isNull);

    w.who.sign(_bo);
    await tester.pumpAndSettle();
    expect(await w.of('chat').shell.host.kept('draft/1'), isNull);
    w.who.sign(_ann);
    await tester.pumpAndSettle();
    expect(await w.of('chat').shell.host.kept('draft/1'), 'half');
    await w.of('chat').shell.host.keep('draft/1', null);
    expect(await w.of('chat').shell.host.kept('draft/1'), isNull);
  });

  testWidgets('another account is given apps of its own, at their start', (
    tester,
  ) async {
    final w = _World(at: 'chat/c/7');
    await w.show(tester);
    final first = w.of('chat');
    first.shell.host.badge(3);
    w.who.sign(_bo);
    await tester.pumpAndSettle();
    expect(first.stopped, isTrue);
    expect(w.of('chat'), isNot(same(first)));
    expect(find.text('chat at ""'), findsOneWidget);
    expect(find.text('3'), findsNothing);

    // The one stopped may still have an answer on its way.
    first.shell.host
      ..go('c/9')
      ..badge(9)
      ..notify(const Notice(id: 'x', title: 'late'));
    expect(await first.shell.host.open('library'), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('chat at ""'), findsOneWidget);
    expect(find.text('9'), findsNothing);
    expect(find.text('late'), findsNothing);

    // And what it still sends goes out as the one it was for.
    w.backends['ann']!.on('chat/1', 'keep', (_) => 'kept');
    await first.shell.backend.call('chat/1', 'keep');
    expect(w.backends['ann']!.calls, ['chat/1 keep']);
    expect(w.backends['bo']!.calls, isEmpty);

    w.who.sign(null);
    await tester.pumpAndSettle();
    expect(w.of('chat').stopped, isTrue);
    expect(find.textContaining('chat at'), findsNothing);
  });

  testWidgets('one renamed is the same one', (tester) async {
    final w = _World();
    await w.show(tester);
    w.who.sign(const Dot(id: 'ann', name: 'Anna'));
    await tester.pumpAndSettle();
    expect(w.started, hasLength(2));
  });

  testWidgets('one app may be told by another who is here', (tester) async {
    final w = _World(
      at: 'chat/c/7',
      me: const Dot(id: 'home', name: '', standsIn: true),
    );
    await w.show(tester);
    final chat = w.of('chat').shell.host, library = w.of('library').shell.host;
    keepAs(chat, _ann);
    await chat.keep('draft/1', 'half');
    await library.keep('at', 'p. 7');
    // The shell hears it later: the first is theirs already.
    w.who.sign(_ann);
    await tester.pumpAndSettle();
    expect(await chat.kept('draft/1'), 'half');
    expect(await library.kept('at'), isNull);
  });

  testWidgets('one named after another stood in for them is the same one', (
    tester,
  ) async {
    final w = _World(
      at: 'chat/c/7',
      me: const Dot(id: 'home', name: '', standsIn: true),
    );
    await w.show(tester);
    final chat = w.of('chat');
    await chat.shell.host.keep('draft/1', 'whose?');
    w.who.sign(_ann);
    await tester.pumpAndSettle();
    expect(w.started, hasLength(2));
    expect(chat.stopped, isFalse);
    expect(find.text('chat at "c/7"'), findsOneWidget);
    // What is kept is theirs from now on, and nobody else's.
    expect(await chat.shell.host.kept('draft/1'), isNull);
    await chat.shell.host.keep('draft/1', 'half');
    w.who.sign(_bo);
    await tester.pumpAndSettle();
    expect(chat.stopped, isTrue);
    expect(await w.of('chat').shell.host.kept('draft/1'), isNull);
    w.who.sign(_ann);
    await tester.pumpAndSettle();
    expect(await w.of('chat').shell.host.kept('draft/1'), 'half');
  });

  testWidgets('files go to the app in front', (tester) async {
    final w = _World(at: 'chat');
    await w.show(tester);
    final got = <String>[];
    expect(w.device.takes!(), isFalse, reason: 'nobody would take one');
    w.of('chat').shell.host.dropped.listen((f) => got.add('chat ${f.length}'));
    w
        .of('library')
        .shell
        .host
        .dropped
        .listen((f) => got.add('library ${f.length}'));
    expect(w.device.takes!(), isTrue);
    w.device.dragged.value = true;
    expect(w.of('chat').shell.host.dragged.value, isTrue);
    expect(w.of('library').shell.host.dragged.value, isFalse);
    w.device.dragged.value = false;
    w.device.drops.add([
      PickedFile(
        name: 'a.txt',
        type: 'text/plain',
        length: 1,
        open: () => Stream.value([65]),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(got, ['chat 1']);
    expect(w.of('chat').shell.host.dragged.value, isFalse);
  });

  testWidgets('what is pasted goes to the app in front, if it takes any', (
    tester,
  ) async {
    final w = _World(at: 'chat');
    await w.show(tester);
    final file = PickedFile(
      name: 'image.png',
      type: 'image/png',
      length: 1,
      open: () => Stream.value([65]),
    );
    final got = <String>[];
    void hear(String app) =>
        w.of(app).shell.host.pasted.listen((f) => got.add(app));
    hear('library');
    expect(w.device.pastes!([file]), isFalse, reason: 'left to the browser');
    hear('chat');
    expect(w.device.pastes!([file]), isTrue);
    await tester.pumpAndSettle();
    expect(got, ['chat']);
  });

  testWidgets('the browser asks before closing what would be lost', (
    tester,
  ) async {
    final w = _World();
    await w.show(tester);
    expect(w.device.loses!(), isFalse);
    w.of('chat').unsaved = true;
    expect(w.device.loses!(), isTrue);
  });

  testWidgets('a shell without settings has no tab for them, nor an address', (
    tester,
  ) async {
    for (final width in [1000.0, 400.0]) {
      final w = _World(at: 'settings/', settings: false);
      await w.show(tester, width: width);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('library at ""'), findsOneWidget);
      expect(await w.of('library').shell.host.open('settings'), isFalse);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('one app alone has no tabs', (tester) async {
    for (final width in [1000.0, 400.0]) {
      final w = _World(
        at: 'library/s/7',
        settings: false,
        unlisted: {'chat', 'studio'},
      );
      await w.show(tester, width: width);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      final page = tester.element(find.text('library at "s/7"'));
      await w.of('library').shell.host.open('chat');
      await tester.pumpAndSettle();
      expect(find.text('LIBRARY'), findsOneWidget);
      expect(
        tester.element(find.text('library at "s/7"', skipOffstage: false)),
        same(page),
        reason: 'the tabs come beside it',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('one app and settings are two tabs', (tester) async {
    final w = _World(unlisted: {'chat', 'studio'});
    await w.show(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('the shell\'s own'), findsOneWidget);
  });

  testWidgets('an unlisted app has a tab only while one is in it', (
    tester,
  ) async {
    for (final width in [1000.0, 400.0]) {
      final w = _World(unlisted: {'chat'});
      await w.show(tester, width: width);
      expect(find.text('CHAT'), findsNothing);
      final host = w.of('library').shell.host;
      expect(host.has('chat'), isTrue);
      expect(await host.open('chat', 'c/1'), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('CHAT'), findsOneWidget);
      expect(find.text('chat at "c/1"'), findsOneWidget);
      await tester.tap(find.text('LIBRARY'));
      await tester.pumpAndSettle();
      expect(find.text('CHAT'), findsNothing);
      expect(
        find.text('chat at "c/1"', skipOffstage: false),
        findsOneWidget,
        reason: 'left as it was',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('before the person goes, every app saves what it can', (
    tester,
  ) async {
    final w = _World();
    Future<void> nothing() async {
      expect(w.exit.losing, isEmpty);
      expect(await w.exit.settle(), isTrue);
    }

    await nothing();
    await w.show(tester);
    await nothing();
    w.of('chat').unsaved = true;
    expect(w.exit.losing, {'chat'});
    expect(await w.exit.settle(), isFalse);
    expect(w.of('library').settled, 2, reason: 'asked, though chat would lose');

    // Of another account, the apps are others.
    w.who.sign(_bo);
    await tester.pumpAndSettle();
    await nothing();
    await tester.pumpWidget(const SizedBox());
    expect(w.exit.losing, isEmpty);
  });

  testWidgets('settings are the shell\'s, then those of the apps that have '
      'any', (tester) async {
    final w = _World();
    await w.show(tester, width: 400);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('the shell\'s own'), findsOneWidget);
    expect(find.text('settings of chat'), findsOneWidget);
    expect(find.text('settings of library'), findsNothing);
    expect(w.device.history.now.at, 'settings/');
  });
}

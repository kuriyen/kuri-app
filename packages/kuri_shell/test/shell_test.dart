import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import 'least_shell.dart';

/// An app that shows where it is and does what a test tells it.
class Probe extends Running {
  Probe(this.shell, this.id);

  final Shell shell;
  final String id;
  bool stopped = false;
  bool unsaved = false;
  bool savable = true;

  @override
  Widget page(BuildContext context) => ValueListenableBuilder(
    valueListenable: shell.host.place,
    builder: (_, place, _) => Text('$id at "$place"'),
  );
  @override
  Widget small(BuildContext context) => Text('$id, small');
  @override
  bool get loses => unsaved;
  @override
  Future<bool> settle() async {
    if (savable) unsaved = false;
    return !loses;
  }

  @override
  void stop() => stopped = true;
}

void main() {
  testWidgets('someone is told of where the shell knows them', (tester) async {
    final told = <String>[];
    Widget page(Widget Function(Widget child) over) => MaterialApp(
      home: over(
        const Row(
          children: [
            Someone(dot: 'bo', sign: true, child: Icon(Icons.person)),
            Someone(dot: 'bo', child: Text('Bo')),
            Someone(dot: null, child: Text('nobody')),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page((child) => child));
    await tester.tap(find.text('Bo'));
    expect(find.byType(InkWell), findsNothing);

    await tester.pumpWidget(
      page((child) => WhoIs(tell: (_, dot) => told.add(dot), child: child)),
    );
    await tester.tap(find.byIcon(Icons.person));
    await tester.tap(find.text('Bo'));
    await tester.tap(find.text('nobody'));
    expect(told, ['bo', 'bo']);
    // The sign is no stop of its own beside the name.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(told, hasLength(3));
    expect(Focus.of(tester.element(find.text('Bo'))).hasPrimaryFocus, isTrue);
    expect(
      tester.getSemantics(find.text('Bo')),
      isSemantics(label: 'Bo', isButton: true, hasTapAction: true),
    );
  });

  final started = <String, List<Probe>>{};
  KuriApp app(String id, {bool small = false}) => KuriApp(
    id: id,
    names: {'en': 'The $id'},
    icon: Icons.circle,
    contracts: {'$id/1'},
    outside: {'https://$id.example'},
    small: small,
    start: (shell) {
      final p = Probe(shell, id);
      (started[id] ??= []).add(p);
      return p;
    },
  );
  Probe of(String id) => started[id]!.last;

  late FakeWho who;
  late FakeBackend backend;
  Future<LeastShellState> show(
    WidgetTester tester,
    List<Entry> apps, {
    double width = 1000,
    Map<String, Uri> addresses = const {},
    void Function(Uri page)? openPage,
  }) async {
    started.clear();
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    who = FakeWho(const Dot(id: 'ana', name: 'Ana'));
    backend = FakeBackend()
      ..on('chat/1', 'chat.list', (_) => {'conversations': <Object?>[]});
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: LeastShell(
            apps: apps,
            who: who,
            backend: backend,
            addresses: addresses,
            openPage: openPage,
          ),
        ),
      ),
    );
    await tester.pump();
    return tester.state(find.byType(LeastShell));
  }

  testWidgets('the tabs are the list', (tester) async {
    await show(tester, [app('library')]);
    expect(find.text('The chat'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await show(tester, [app('library'), app('chat')]);
    expect(find.text('The library'), findsOneWidget);
    expect(find.text('The chat'), findsOneWidget);
  });

  testWidgets('one opens another at a place; back leads back', (tester) async {
    await show(tester, [app('library'), app('chat')]);
    of('library').shell.host.go('work/7');
    await tester.pump();
    expect(await of('library').shell.host.open('chat', 'with/bo'), isTrue);
    await tester.pump();
    expect(find.text('chat at "with/bo"'), findsOneWidget);
    of('chat').shell.host.back();
    await tester.pump();
    expect(find.text('library at "work/7"'), findsOneWidget);
    of('library').shell.host.back();
    await tester.pump();
    expect(find.text('library at ""'), findsOneWidget);
  });

  test('the services an app needs, from its contracts', () {
    expect(app('pub-library').services, {'pub-library'});
  });

  testWidgets('an app this shell does not have', (tester) async {
    await show(tester, [app('library')]);
    final host = of('library').shell.host;
    expect(host.has('chat'), isFalse);
    expect(await host.open('chat'), isFalse);
  });

  testWidgets('one that runs in a program of its own is only opened', (
    tester,
  ) async {
    const elsewhere = Elsewhere(
      id: 'studio',
      names: {'en': 'Studio'},
      icon: Icons.circle,
    );
    final pages = <Uri>[];
    await show(
      tester,
      [app('chat'), elsewhere],
      addresses: {'studio': Uri.parse('https://studio.example/')},
      openPage: pages.add,
    );
    await tester.tap(find.text('Studio'));
    expect(await of('chat').shell.host.open('studio', 'c/7'), isTrue);
    expect(pages.map((p) => '$p'), [
      'https://studio.example/',
      'https://studio.example/#c/7',
    ]);
    await tester.pump();
    expect(find.text('chat at ""'), findsOneWidget);
    // A home without it.
    await tester.pumpWidget(const SizedBox());
    await show(tester, [app('chat'), elsewhere]);
    expect(find.text('Studio'), findsNothing);
    expect(of('chat').shell.host.has('studio'), isFalse);
    expect(await of('chat').shell.host.open('studio'), isFalse);
  });

  testWidgets('only the contracts and origins it named', (tester) async {
    await show(tester, [app('library'), app('chat')]);
    final undeclared = isA<BackendError>().having(
      (e) => e.code,
      'code',
      'undeclared',
    );
    expect(await of('chat').shell.backend.call('chat/1', 'chat.list'), isMap);
    await expectLater(
      of('library').shell.backend.call('chat/1', 'chat.list'),
      throwsA(undeclared),
    );
    final host = of('library').shell.host;
    expect(
      () => host.fetch(Uri.parse('https://elsewhere.example/a')),
      throwsA(undeclared),
    );
    expect(
      (await host.fetch(Uri.parse('https://library.example/a'))).status,
      200,
    );
  });

  testWidgets('another account: a new start, nothing of the last', (
    tester,
  ) async {
    await show(tester, [app('chat')]);
    final first = of('chat');
    await first.shell.host.keep('draft', 'hi');
    who.sign(const Dot(id: 'ana', name: 'Ana B.'));
    await tester.pump();
    expect(started['chat'], hasLength(1), reason: 'only renamed');
    who.sign(const Dot(id: 'bo', name: 'Bo'));
    await tester.pump();
    expect(first.stopped, isTrue);
    expect(started['chat'], hasLength(2));
    expect(await of('chat').shell.host.kept('draft'), isNull);
    who.sign(null);
    await tester.pump();
    expect(of('chat').stopped, isTrue);
    expect(find.text('nobody here'), findsOneWidget);
  });

  testWidgets('before it goes, what would be lost is known', (tester) async {
    final shell = await show(tester, [app('library'), app('chat')]);
    of('chat').unsaved = true;
    expect(shell.loses, isTrue);
    expect(await shell.settle(), isTrue);
    of('chat')
      ..unsaved = true
      ..savable = false;
    expect(await shell.settle(), isFalse);
  });

  testWidgets('told only while it is not seen', (tester) async {
    final shell = await show(tester, [app('library'), app('chat')]);
    final chat = of('chat').shell.host;
    const said = Notice(id: 'c1', title: 'Bo', body: 'hi', place: 'c/1');
    chat.notify(said);
    shell.press(shell.notices[('chat', 'c1')]!, 'chat');
    await tester.pump();
    expect(find.text('chat at "c/1"'), findsOneWidget);
    chat
      ..withdraw('c1')
      ..notify(said);
    expect(shell.notices, isEmpty, reason: 'it is in front of them');
  });

  testWidgets('small, over another app', (tester) async {
    await show(tester, [app('library'), app('chat', small: true)]);
    expect(await of('library').shell.host.ask(WindowForm.small), isFalse);
    await of('library').shell.host.open('chat');
    await tester.pump();
    expect(await of('chat').shell.host.ask(WindowForm.small), isTrue);
    await tester.pump();
    expect(find.text('library at ""'), findsOneWidget);
    expect(find.text('chat, small'), findsOneWidget);
    expect(of('chat').shell.host.seen.value, isTrue);
  });

  testWidgets('a phone has no small windows', (tester) async {
    await show(tester, [app('chat', small: true)], width: 400);
    expect(await of('chat').shell.host.ask(WindowForm.small), isFalse);
  });
}

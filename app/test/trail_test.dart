// The way through the shell and back, with a browser's history under it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_pub_app/shell/trail.dart';

Spot _at(String app, [String place = '']) => (app: app, place: place);

Trail _trail(MemoryHistory history) => Trail(
  history,
  start: 'library',
  has: (app) => {'library', 'chat', 'depot'}.contains(app),
);

Future<Trail> _shown(WidgetTester tester, MemoryHistory history) async {
  final trail = _trail(history);
  addTearDown(trail.dispose);
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: trail.navigator,
      navigatorObservers: [trail.observer],
      home: const Text('the apps'),
    ),
  );
  return trail;
}

void _open(Trail trail, String text, {bool closes = true}) => unawaited(
  showDialog<void>(
    context: trail.navigator.currentContext!,
    builder: (_) => PopScope(
      canPop: closes,
      child: AlertDialog(content: Text(text)),
    ),
  ),
);

void main() {
  test('begins at the address, or at the start for one unknown', () {
    for (final (address, at) in [
      ('', _at('library')),
      ('chat', _at('chat')),
      ('chat/', _at('chat')),
      ('chat/c/7?x=1', _at('chat', 'c/7?x=1')),
      ('mail/inbox', _at('library')),
    ]) {
      final history = MemoryHistory(address);
      expect(_trail(history).at, at, reason: address);
      expect(history.stops, [(at: '${at.app}/${at.place}', over: 0)]);
    }
  });

  test('goes, and back again, and tells each time', () async {
    final history = MemoryHistory();
    final trail = _trail(history);
    final told = <Spot>[];
    trail.addListener(() => told.add(trail.at));
    trail
      ..go(_at('chat', 'c/7'))
      ..go(_at('chat', 'c/7'))
      ..go(_at('depot'))
      ..back();
    await pumpEventQueue();
    expect(trail.at, _at('chat', 'c/7'));
    history.forward();
    await pumpEventQueue();
    expect(told, [
      _at('chat', 'c/7'),
      _at('depot'),
      _at('chat', 'c/7'),
      _at('depot'),
    ]);
    expect(history.stops, hasLength(3));
  });

  test('a place that takes another\'s leaves no stop of its own', () async {
    final history = MemoryHistory();
    final trail = _trail(history)
      ..go(_at('chat', 'new'))
      ..go(_at('chat', 'c/7'), replace: true);
    expect(history.stops.map((s) => s.at), ['library/', 'chat/c/7']);
    trail.back();
    await pumpEventQueue();
    expect(trail.at, _at('library'));
  });

  testWidgets('back closes what lies open first', (tester) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    trail.go(_at('chat'));
    _open(trail, 'one');
    await tester.pumpAndSettle();
    _open(trail, 'two');
    await tester.pumpAndSettle();
    expect(history.now, (at: 'chat/', over: 2));

    history.back();
    await tester.pumpAndSettle();
    expect(find.text('two'), findsNothing);
    expect(find.text('one'), findsOneWidget);
    history.back();
    await tester.pumpAndSettle();
    expect(find.text('one'), findsNothing);
    expect(trail.at, _at('chat'));
    history.back();
    await tester.pumpAndSettle();
    expect(trail.at, _at('library'));
  });

  testWidgets('closed by its own button, it leaves no stop to go back to', (
    tester,
  ) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    trail.go(_at('chat'));
    _open(trail, 'one');
    await tester.pumpAndSettle();
    trail.navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(history.now, (at: 'chat/', over: 0));
    history.back();
    await tester.pumpAndSettle();
    expect(trail.at, _at('library'));
  });

  testWidgets('a dialog that closes and leads elsewhere, at once', (
    tester,
  ) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    trail.go(_at('depot'));
    _open(trail, 'one');
    await tester.pumpAndSettle();
    trail.navigator.currentState!.pop();
    trail.go(_at('chat', 'c/7'));
    expect(trail.at, _at('chat', 'c/7'), reason: 'shown before the history is');
    await tester.pumpAndSettle();
    expect(history.stops, [
      (at: 'library/', over: 0),
      (at: 'depot/', over: 0),
      (at: 'chat/c/7', over: 0),
    ]);
    expect(history.now, history.stops.last, reason: 'gone back once');
    expect(trail.at, _at('chat', 'c/7'));
  });

  testWidgets('a dialog that gives way to the next, at once', (tester) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    _open(trail, 'one');
    await tester.pumpAndSettle();
    trail.navigator.currentState!.pop();
    _open(trail, 'two');
    await tester.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);
    expect(history.now, (at: 'library/', over: 1));
    history.back();
    await tester.pumpAndSettle();
    expect(find.text('two'), findsNothing);
    expect(history.now, (at: 'library/', over: 0));
  });

  testWidgets('gone elsewhere with a dialog open, then closed', (tester) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    _open(trail, 'one');
    await tester.pumpAndSettle();
    trail.go(_at('chat'));
    trail.navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(trail.at, _at('chat'));
    expect(history.stops, [(at: 'library/', over: 0), (at: 'chat/', over: 0)]);
  });

  testWidgets('what will not close stays, and so does the person', (
    tester,
  ) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    trail.go(_at('chat'));
    _open(trail, 'sending', closes: false);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      history.back();
      await tester.pumpAndSettle();
      expect(find.text('sending'), findsOneWidget);
      expect(trail.at, _at('chat'));
      expect(history.now, (at: 'chat/', over: 1));
    }
  });

  testWidgets('forward opens nothing again', (tester) async {
    final history = MemoryHistory();
    final trail = await _shown(tester, history);
    _open(trail, 'one');
    await tester.pumpAndSettle();
    history.back();
    await tester.pumpAndSettle();
    history.forward();
    await tester.pumpAndSettle();
    expect(find.text('one'), findsNothing);
    expect(history.now, (at: 'library/', over: 0));
  });
}

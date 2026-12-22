// How a person without a Tinker gets one: they press here and answer in
// another app, and the page finds out by itself.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_view/tinker_view.dart';

import 'fake_source.dart';

const _notLinked = TinkerFault('not_linked', 'ana has no assistant here');
const _second = Duration(seconds: 1);

/// 21:35 where the test runs.
final _until = DateTime(2026, 12, 22, 21, 35).millisecondsSinceEpoch;
Map<String, Object?> get _waits => {
  'state': 'asked',
  'until': _until,
  'in': 'the accounts’ app',
};
const _agreed = {'state': 'linked', 'account': 'acc-17'};
const _none = {'state': 'none'};
Map<String, Object?> _ended(String how, [String why = 'so']) => {
  'state': 'ended',
  'how': how,
  'why': why,
};

void main() {
  late FakeSource source;

  final opened = <Uri>[];

  Future<void> open(
    WidgetTester tester, {
    Object says = _none,
    bool opens = true,
  }) async {
    opened.clear();
    source = FakeSource()
      ..refuseFollow = _notLinked
      ..linkingSays = says;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TinkerView(source: source, onOpen: opens ? opened.add : null),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await settle(tester);
  }

  final connect = find.widgetWithText(FilledButton, 'Connect Tinker');
  final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
  final waiting = find.text('Answer in the accounts’ app.');

  testWidgets('they press, answer elsewhere, and the conversation is there', (
    tester,
  ) async {
    await open(tester);
    expect(connect, findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: 'no one is there');
    await tester.tap(connect);
    await settle(tester);
    expect(source.calls, ['link']);
    expect(tester.widget<FilledButton>(connect).enabled, isFalse);
    source.linkingSays = _waits;
    source.reply(_waits);
    await settle(tester);
    expect(waiting, findsOneWidget);
    expect(find.textContaining('9:35'), findsOneWidget);
    expect(connect, findsNothing);

    // It is asked after now and then, while nothing else is pressed.
    final looks = source.looks;
    for (var i = 0; i < 10; i++) {
      await settle(tester, _second);
    }
    expect(source.looks - looks, inInclusiveRange(4, 8));
    expect(waiting, findsOneWidget);

    source
      ..linkingSays = _agreed
      ..refuseFollow = null;
    final follows = source.follows.length;
    await settle(tester, _second * 2);
    expect(source.follows, hasLength(follows + 1), reason: 'at once');
    source.now.welcome('a', account: 'acc-17');
    await settle(tester);
    expect(waiting, findsNothing);
    expect(connect, findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      find.text('Tinker is ready, with the account acc-17.'),
      findsOneWidget,
    );
    // Nobody asks any more.
    final done = source.looks;
    for (var i = 0; i < 10; i++) {
      source.now.still();
      await settle(tester, _second);
    }
    expect(source.looks, done);
  });

  testWidgets('a page that comes back finds the question that waits', (
    tester,
  ) async {
    await open(tester, says: _waits);
    expect(waiting, findsOneWidget);
    expect(source.calls, isEmpty, reason: 'it asks nobody again');
  });

  testWidgets('a button opens the question where it is answered', (
    tester,
  ) async {
    final there = find.widgetWithText(FilledButton, 'Open the accounts’ app');
    const address = 'https://account.example/q/7';
    await open(tester, says: {..._waits, 'open': address});
    expect(find.textContaining('opens account.example.'), findsOneWidget);
    await tester.tap(there);
    expect(opened, [Uri.parse(address)]);
    expect(source.calls, isEmpty, reason: 'to open it answers nothing');
    expect(cancel, findsOneWidget);

    for (final (says, opens) in [
      ('', true),
      ('javascript:alert(1)', true),
      ('http://account.example/q/7', true),
      ('https:///q/7', true),
      (address, false),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, says: {..._waits, 'open': says}, opens: opens);
      expect(waiting, findsOneWidget);
      expect(there, findsNothing, reason: says);
      expect(find.textContaining('The button'), findsNothing, reason: says);
    }
  });

  testWidgets('the site is the one it opens, whatever the address looks like', (
    tester,
  ) async {
    for (final (address, site) in [
      ('https://account.example@other.example/q', 'other.example'),
      (
        'https://account.example.other.example/',
        'account.example.other.example',
      ),
      ('https://other.example:8443/account.example', 'other.example:8443'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, says: {..._waits, 'open': address});
      expect(find.textContaining(' opens $site.'), findsOneWidget);
    }
  });

  testWidgets('they take it back', (tester) async {
    await open(tester, says: _waits);
    await tester.tap(cancel);
    await settle(tester);
    expect(source.calls, ['stop linking']);
    source.linkingSays = _none;
    source.reply(_none);
    await settle(tester);
    expect(waiting, findsNothing);
    expect(connect, findsOneWidget);
  });

  testWidgets('taking it back too late is no loss', (tester) async {
    await open(tester, says: _waits);
    source
      ..refuseFollow = null
      ..linkingSays = _agreed;
    await tester.tap(cancel);
    await settle(tester);
    source.reply(_agreed);
    await settle(tester);
    source.now.welcome('a');
    await settle(tester);
    expect(find.text('Tinker is ready.'), findsOneWidget);
  });

  testWidgets('a cancel that did not arrive leaves the question shown', (
    tester,
  ) async {
    await open(tester, says: _waits);
    await tester.tap(cancel);
    await settle(tester);
    source.reply(Exception('lost'));
    await settle(tester);
    expect(waiting, findsOneWidget);
    expect(tester.widget<OutlinedButton>(cancel).enabled, isTrue);
  });

  testWidgets('how it came to nothing is said, and they may ask again', (
    tester,
  ) async {
    await open(tester, says: _waits);
    for (final (ends, said) in [
      (_ended('refused'), 'The answer was no.'),
      (_ended('expired'), 'Nobody answered in time.'),
      (
        _ended('taken'),
        'Another link is in the way: that account’s Tinker is with someone '
            'else here, or yours is another account’s. Take the old one away '
            'first, where you just answered.',
      ),
      (_ended('no_assistant'), 'That account has no Tinker.'),
      (
        _ended('unreachable'),
        'You were not asked: the accounts cannot be reached now.',
      ),
      (_ended('failed'), 'That did not work: so'),
      (_ended('a word of tomorrow', ''), 'That did not work.'),
    ]) {
      source.linkingSays = ends;
      await settle(tester, _second * 2);
      expect(find.text(said), findsOneWidget, reason: '$ends');
      await tester.tap(connect);
      await settle(tester);
      source.linkingSays = _waits;
      source.reply(_waits);
      await settle(tester);
      expect(find.text(said), findsNothing);
      expect(waiting, findsOneWidget);
    }
  });

  testWidgets('a question that could not be put says why', (tester) async {
    await open(tester);
    for (final (error, said) in <(Exception, String)>[
      (
        const TinkerFault('no_conversation', 'gone'),
        'You were not asked: Tinker does not run now.',
      ),
      (
        const TinkerFault('storage', 'it broke'),
        'You were not asked: it broke',
      ),
      (Exception('lost'), 'You were not asked: there is no connection.'),
    ]) {
      await tester.tap(connect);
      await settle(tester);
      // How an earlier one ended is not said in its place.
      source.linkingSays = _ended('refused');
      source.reply(error);
      await settle(tester);
      expect(find.text(said), findsOneWidget);
      final looks = source.looks;
      for (var i = 0; source.looks == looks && i < 20; i++) {
        await settle(tester, _second);
      }
      expect(source.looks, greaterThan(looks));
      expect(find.text(said), findsOneWidget);
    }
  });

  testWidgets('where nobody can be asked, nothing is offered', (tester) async {
    for (final says in [
      TinkerFault.unknownHere,
      const TinkerFault('read_only'),
    ]) {
      await open(tester, says: says);
      expect(connect, findsNothing);
      expect(find.text('You have no Tinker here yet.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('one that was linked long ago is not followed over and over', (
    tester,
  ) async {
    await open(tester, says: _agreed);
    expect(connect, findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await settle(tester, _second);
    }
    expect(source.follows.length, lessThan(8));
  });

  group('when Tinker is taken away', () {
    Future<void> takenAway(WidgetTester tester) async {
      await open(tester);
      source.refuseFollow = null;
      await settle(tester, _second);
      source.now
        ..welcome('a')
        ..event(1, 'turn', {'turn': 't1', 'message': 'm1', 'text': 'do it'})
        ..event(2, 'queued', {'message': 'm2', 'text': 'and this after'})
        ..event(3, 'question', {
          'question': 'q1',
          'turn': 't1',
          'tool': 'Bash',
        });
      await settle(tester, _second);
      expect(find.text('and this after'), findsOneWidget);
      expect(find.text('May Tinker use Bash?'), findsOneWidget);
      source.refuseFollow = _notLinked;
      source.now
        ..event(4, 'ended', {'turn': 't1', 'how': 'failed', 'text': ''})
        ..event(5, 'down', {'error': 'not_linked', 'why': 'taken back'});
      unawaited(source.now.items.close());
      await settle(tester);
    }

    testWidgets('what waited for it is gone, and they can link anew', (
      tester,
    ) async {
      await takenAway(tester);
      expect(find.text('do it'), findsOneWidget, reason: 'it was said');
      expect(find.text('and this after'), findsNothing);
      expect(find.text('May Tinker use Bash?'), findsNothing);
      expect(find.text('Stop'), findsNothing);
      expect(connect, findsOneWidget);
    });

    testWidgets('the conversation goes on once it is linked again', (
      tester,
    ) async {
      await takenAway(tester);
      source.refuseFollow = null;
      await settle(tester, _second * 2);
      expect(source.now.since, 5);
      source.now.welcome('a', last: 5);
      await settle(tester);
      expect(find.text('Tinker is ready.'), findsOneWidget);
      expect(find.text('do it'), findsOneWidget);
      expect(connect, findsNothing);
    });

    testWidgets('and a page that reads it all anew knows it is linked', (
      tester,
    ) async {
      await open(tester);
      source.refuseFollow = null;
      await settle(tester, _second);
      source.now
        ..welcome('a', last: 3)
        ..event(1, 'queued', {'message': 'm2', 'text': 'and this after'})
        ..event(2, 'down', {'error': 'no_conversation', 'why': 'away'})
        ..event(3, 'down', {'error': 'not_linked', 'why': 'taken back'});
      await settle(tester);
      expect(find.text('Tinker is ready.'), findsOneWidget);
      expect(find.text('and this after'), findsNothing);
    });
  });
}

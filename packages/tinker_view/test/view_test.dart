import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_view/tinker_view.dart';

import 'fake_source.dart';

void main() {
  late FakeSource source;

  Future<void> open(WidgetTester tester, {TargetPlatform? platform}) async {
    source = FakeSource();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform ?? TargetPlatform.linux),
        home: Scaffold(body: TinkerView(source: source)),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
    });
  }

  /// The events of a turn that did a bit of everything.
  void sample() {
    source.now
      ..welcome('a', last: 13)
      ..event(1, 'turn', {'turn': 't1', 'message': 'm1', 'text': 'make it so'})
      ..event(2, 'doing', {'turn': 't1', 'tool': 'Read', 'detail': 'app.css'})
      ..event(3, 'remark', {'turn': 't1', 'text': '## Plan\n- **one** `x`'})
      ..event(4, 'refused', {
        'turn': 't1',
        'tool': 'Bash',
        'detail': 'curl',
        'why': 'a rule says no',
      })
      ..event(5, 'question', {
        'question': 'q1',
        'turn': 't1',
        'tool': 'Edit',
        'detail': 'page.html',
      })
      ..event(6, 'answered', {'question': 'q1', 'answer': 'deny'})
      ..event(7, 'unheard', {'text': 'a kind from the future'})
      ..event(8, 'notice', {'text': 'the login expires soon'})
      ..event(9, 'ended', {
        'turn': 't1',
        'how': 'done',
        'text': 'Done, [here](https://elsewhere.example).',
        'cut': true,
      })
      ..event(10, 'turn', {'turn': 't2', 'text': ''})
      ..event(11, 'ended', {'turn': 't2', 'how': 'stopped', 'text': ''})
      ..event(12, 'turn', {'turn': 't3', 'text': ''})
      ..event(13, 'ended', {
        'turn': 't3',
        'how': 'failed',
        'text': '',
        'why': 'no room',
      });
  }

  testWidgets('everything that was said and done is there, as text', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    sample();
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    for (final shown in [
      'make it so',
      'Read',
      'app.css',
      'Plan\n• one x',
      'Not allowed, and you were not asked: Bash',
      'curl',
      'Because: a rule says no',
      'Not allowed: Edit',
      'Done, here (https://elsewhere.example).',
      'The rest is not shown.',
      'Stopped.',
      'This failed: no room',
    ]) {
      expect(find.text(shown), findsOneWidget, reason: shown);
    }
    expect(
      find.textContaining('From Tinker’s program: the login expires soon'),
      findsOneWidget,
    );
    expect(find.textContaining('future'), findsNothing);
    // Nothing the assistant wrote can be pressed.
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        expect(span is TextSpan && span.recognizer != null, false);
        return true;
      });
    }
  });

  testWidgets('a question is answered only once it could be read', (
    tester,
  ) async {
    await open(tester);
    source.now
      ..welcome('a')
      ..event(1, 'turn', {'turn': 't1', 'text': ''})
      ..event(2, 'question', {
        'question': 'q1',
        'turn': 't1',
        'tool': 'Bash',
        'detail': 'rm \u202Etxt.a',
        'cut': true,
      });
    await settle(tester);
    expect(find.text('May Tinker use Bash?'), findsOneWidget);
    expect(find.text('rm [U+202E]txt.a'), findsOneWidget);
    expect(find.textContaining('You do not see all of it'), findsOneWidget);
    expect(find.text('Tinker waits for your answer.'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await settle(tester, const Duration(milliseconds: 700));
    await tester.tap(find.text('Allow'));
    expect(source.calls, isEmpty);
    await settle(tester, const Duration(milliseconds: 100));
    await tester.tap(find.text('Allow'));
    await settle(tester);
    expect(source.calls, ['answer a q1 true']);
    expect(find.text('Allow'), findsNothing);
    expect(find.text('Allowing it…'), findsOneWidget);
    source.reply(Exception('the link broke'));
    await settle(tester);
    expect(find.textContaining('Answer again'), findsOneWidget);
    await settle(tester, const Duration(milliseconds: 800));
    await tester.tap(find.text('Do not allow'));
    await settle(tester);
    source.reply(const TinkerFault('not_found'));
    await settle(tester);
    expect(find.textContaining('changed nothing'), findsOneWidget);
    expect(
      find.text('Asked, and over without an answer: Bash'),
      findsOneWidget,
    );
    expect(find.text('Allow'), findsNothing);
  });

  testWidgets('a question counts as read from when it is in sight', (
    tester,
  ) async {
    await open(tester);
    source.now.welcome('a');
    for (var i = 1; i <= 40; i++) {
      source.now.event(i, 'text', {'turn': 't0', 'text': 'line $i'});
    }
    source.now
      ..event(41, 'turn', {'turn': 't1', 'text': ''})
      ..event(42, 'question', {
        'question': 'q1',
        'turn': 't1',
        'tool': 'Bash',
        'detail': 'ls',
        'cut': false,
      });
    await settle(tester, const Duration(seconds: 1));
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final end = list.position.pixels;
    final up = end == list.position.minScrollExtent ? 60.0 : -60.0;
    // Far enough that the buttons are out of sight, and not so far that the
    // list lets go of them.
    list.position.jumpTo(end + up);
    await settle(tester, const Duration(seconds: 5));
    expect(find.text('Allow'), findsOneWidget);
    expect(find.text('Allow').hitTestable(), findsNothing);
    list.position.jumpTo(end);
    await settle(tester);
    await settle(tester, const Duration(milliseconds: 700));
    await tester.tap(find.text('Allow'));
    expect(source.calls, isEmpty);
    await settle(tester, const Duration(milliseconds: 100));
    await tester.tap(find.text('Allow'));
    await settle(tester);
    expect(source.calls, ['answer a q1 true']);
    source.reply(true);
    await settle(tester);
  });

  testWidgets('a question that is long says so beside the buttons', (
    tester,
  ) async {
    await open(tester);
    source.now
      ..welcome('a')
      ..event(1, 'question', {
        'question': 'q1',
        'turn': 't1',
        'tool': 'Bash',
        'detail': 'echo\n' * 60,
      });
    await settle(tester);
    // It opens at its end, where the buttons are.
    expect(find.text('Allow').hitTestable(), findsOneWidget);
    expect(find.textContaining('This is long').hitTestable(), findsOneWidget);
  });

  testWidgets('Enter sends, unless it belongs to something else', (
    tester,
  ) async {
    await open(tester);
    source.now.welcome('a');
    source.replies.addAll(['m1', 'm2']);
    await settle(tester);
    expect(find.textContaining('Say what you want done'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, 'one');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(source.calls, isEmpty);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'ni',
        composing: TextRange(start: 0, end: 2),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(source.calls, isEmpty);
    await tester.enterText(field, '你好');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(source.calls, ['say 你好']);
    expect(tester.widget<TextField>(field).controller!.text, '');
    expect(find.text('你好'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.enterText(field, 'two');
    await tester.tap(find.text('Send'));
    await settle(tester);
    expect(source.calls, ['say 你好', 'say two']);
  });

  // In a browser with a screen reader, the browser's own focus stays on what
  // was pressed. A field given Flutter's focus alone would look ready and
  // lose what is typed.
  for (final reader in [false, true]) {
    testWidgets(
      reader
          ? 'with a screen reader, sending leaves the focus where it is'
          : 'sending goes back to the field',
      (tester) async {
        await open(tester);
        source.now.welcome('a');
        source.replies.add('m1');
        await settle(tester);
        await tester.enterText(find.byType(TextField), 'bigger');
        final field = Focus.of(tester.element(find.byType(EditableText)));
        field.unfocus();
        await tester.pump();
        await tester.tap(find.text('Send'));
        await settle(tester);
        expect(source.calls, ['say bigger']);
        expect(field.hasFocus, !reader);
      },
      semanticsEnabled: reader,
    );
  }

  testWidgets('a phone\'s Enter begins a new line', (tester) async {
    await open(tester, platform: TargetPlatform.android);
    source.now.welcome('a');
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'one');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(source.calls, isEmpty);
  });

  testWidgets('words that may be lost can be said again once looked for', (
    tester,
  ) async {
    await open(tester);
    source.now.welcome('a');
    source.replies.addAll([
      const TinkerFault('storage'),
      const TinkerFault('busy'),
    ]);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'one');
    await tester.tap(find.text('Send'));
    await settle(tester);
    expect(find.textContaining('Looking…'), findsOneWidget);
    expect(find.text('Send again'), findsNothing);
    source.now.welcome('a');
    await settle(tester);
    expect(find.textContaining('does not show it'), findsOneWidget);
    await tester.tap(find.text('Send again'));
    await settle(tester);
    expect(source.calls, ['say one', 'say one']);
    expect(find.textContaining('too many messages'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'two');
    await tester.tap(find.text('Take back'));
    await settle(tester);
    expect(find.text('one\ntwo'), findsOneWidget);
    expect(find.text('one'), findsNothing);
  });

  testWidgets('what waits its turn is shown, and the running turn is stopped', (
    tester,
  ) async {
    await open(tester);
    source.now
      ..welcome('a')
      ..event(1, 'turn', {'turn': 't1', 'message': 'm1', 'text': 'one'})
      ..event(2, 'queued', {'message': 'm2', 'text': 'two'});
    await settle(tester);
    expect(find.text('Waits its turn.'), findsOneWidget);
    expect(find.text('Tinker is at work…'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await settle(tester);
    expect(source.calls, ['stop a t1']);
    expect(find.text('Stopping…'), findsOneWidget);
    source.reply('');
    source.now
      ..event(3, 'ended', {'turn': 't1', 'how': 'stopped', 'text': ''})
      ..event(4, 'turn', {'turn': 't2', 'message': 'm2', 'text': 'two'});
    await settle(tester);
    expect(find.text('Waits its turn.'), findsNothing);
    expect(find.text('two'), findsOneWidget);
    expect(find.text('Tinker is at work…'), findsOneWidget);
  });

  testWidgets('it stays at the end, and where the person reads', (
    tester,
  ) async {
    await open(tester);
    source.now.welcome('a', last: 100);
    for (var n = 1; n <= 100; n++) {
      source.now.event(n, 'remark', {'text': 'old $n'});
    }
    await settle(tester);
    expect(find.text('old 100').hitTestable(), findsOneWidget);
    for (var n = 101; n <= 160; n++) {
      source.now.event(n, 'remark', {'text': 'new $n'});
      if (n % 7 == 0) await settle(tester);
    }
    await settle(tester);
    expect(find.text('new 160').hitTestable(), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await settle(tester);
    final read = find.textContaining(RegExp('^(old|new)')).hitTestable().first;
    final text = tester.widget<Text>(read).textSpan!.toPlainText();
    final place = tester.getTopLeft(find.text(text));
    source.now.event(161, 'question', {'question': 'q1', 'turn': 't1'});
    source.now.event(162, 'remark', {'text': 'newest'});
    await settle(tester);
    expect(tester.getTopLeft(find.text(text)), place);
    expect(find.text('newest').hitTestable(), findsNothing);
    await tester.tap(find.text('Show'));
    await settle(tester);
    expect(find.text('newest').hitTestable(), findsOneWidget);
    expect(find.text('Show'), findsNothing);

    // Back to the very first.
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
      await settle(tester);
    }
    expect(find.text('old 1').hitTestable(), findsOneWidget);
  });

  testWidgets('another log is shown anew', (tester) async {
    await open(tester);
    sample();
    await settle(tester);
    unawaited(source.now.items.close());
    await settle(tester);
    await settle(tester, const Duration(seconds: 1));
    source.now.welcome('b', last: 1, missed: 4);
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    source.now.event(1, 'remark', {'text': 'hello'});
    await settle(tester);
    expect(find.text('hello').hitTestable(), findsOneWidget);
    expect(find.text('make it so'), findsNothing);
    expect(find.text('What was before is not kept.'), findsOneWidget);
  });

  testWidgets('why there is no conversation is said', (tester) async {
    await open(tester);
    source.refuseFollow = const TinkerFault('read_only');
    unawaited(source.now.items.close());
    await settle(tester);
    expect(find.textContaining('connection broke'), findsOneWidget);
    await settle(tester, const Duration(seconds: 1));
    expect(find.textContaining('Only an owner'), findsOneWidget);
    source.refuseFollow = const TinkerFault('odd', 'the moon is full');
    await settle(tester, const Duration(seconds: 2));
    expect(find.textContaining('the moon is full'), findsOneWidget);
    // A device that wakes does not wait for the next try.
    source.refuseFollow = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    source.now.welcome('a');
    await settle(tester);
    expect(find.textContaining('the moon is full'), findsNothing);
  });

  testWidgets('a long command is folded', (tester) async {
    await open(tester);
    source.now
      ..welcome('a')
      ..event(1, 'doing', {
        'turn': 't1',
        'tool': 'Bash',
        'detail': 'a\nb\nc\nd',
        'cut': true,
      });
    await settle(tester);
    expect(find.text('a\nb …'), findsOneWidget);
    expect(find.text('The rest is not shown.'), findsNothing);
    await tester.tap(find.text('Bash'));
    await settle(tester);
    expect(find.text('a\nb\nc\nd'), findsOneWidget);
    expect(find.text('The rest is not shown.'), findsOneWidget);
  });
}

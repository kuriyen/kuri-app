import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_view/src/conversation.dart';
import 'package:tinker_view/src/source.dart';
import 'package:tinker_view/src/talk.dart';

import 'fake_source.dart';

void main() {
  late FakeSource source;
  late Talk talk;
  late Conversation c;

  /// Runs [body] with a clock that moves only when the test says so.
  void on(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        source = FakeSource();
        talk = Talk(source);
        c = talk.conversation;
        await body(tester);
        talk.dispose();
        await settle(tester);
        expect(source.now.left || source.refuseFollow != null, true);
      });

  on('the next stream goes on from where the last one was', (tester) async {
    expect(source.now.log, null);
    expect(c.link, isA<Connecting>());
    source.now.welcome('a', last: 1);
    source.now.event(1, 'remark', {'text': 'one'});
    await settle(tester, const Duration(seconds: 30));
    source.now.still();
    await settle(tester, const Duration(seconds: 30));
    expect(c.link, isA<Up>());
    unawaited(source.now.items.close());
    await settle(tester);
    expect(source.follows, hasLength(2));
    expect((source.now.log, source.now.since), ('a', 1));
    // Nothing of this is to be seen.
    expect(c.link, isA<Up>());
    expect(c.entries, hasLength(1));
  });

  on('a stream that says nothing any more is opened again', (tester) async {
    source.now.welcome('a');
    await settle(tester, const Duration(seconds: 30));
    source.now.still();
    await settle(tester, const Duration(seconds: 39));
    expect(source.follows, hasLength(1));
    await settle(tester, const Duration(seconds: 1));
    expect(c.link, isA<Broken>());
    expect(source.follows, hasLength(2));
    source.now.welcome('a');
    await settle(tester);
    expect(c.link, isA<Up>());
  });

  on('a refusal is told, and asked again more and more seldom', (tester) async {
    source.refuseFollow = const TinkerFault('not_linked');
    unawaited(source.now.items.close());
    await settle(tester);
    // A stream without a welcome is no conversation.
    expect(c.link, isA<Broken>());
    await settle(tester, const Duration(seconds: 1));
    expect(c.link, const Down(TinkerFault('not_linked')));
    for (var second = 0; second < 60; second++) {
      await settle(tester, const Duration(seconds: 1));
    }
    final asked = source.follows.length;
    expect(asked, inInclusiveRange(5, 8));
    source.refuseFollow = TinkerFault.unreachable;
    await settle(tester, const Duration(seconds: 15));
    expect(source.follows, hasLength(asked + 1));
    expect(c.link, isA<Broken>());
    // Someone knows better than to wait.
    source.refuseFollow = null;
    talk.again();
    await settle(tester);
    source.now.welcome('a');
    await settle(tester);
    expect(c.link, isA<Up>());
  });

  on('a stream that ends at once is not opened over and over', (tester) async {
    for (final seconds in [1, 2, 4, 8, 15, 15]) {
      final opened = source.follows.length;
      source.now.welcome('a');
      unawaited(source.now.items.close());
      await settle(tester);
      await settle(tester, Duration(milliseconds: seconds * 1000 - 1));
      expect(source.follows, hasLength(opened));
      await settle(tester, const Duration(milliseconds: 1));
      expect(source.follows, hasLength(opened + 1));
      expect(c.link, isA<Up>());
    }
  });

  on('words go one after another, and only when there are any', (tester) async {
    source.now.welcome('a');
    await settle(tester);
    expect(talk.say(' \n'), false);
    expect(talk.say('one'), true);
    expect(talk.say('two'), true);
    await settle(tester);
    expect(source.calls, ['say one']);
    source.reply('m1');
    await settle(tester);
    expect(source.calls, ['say one', 'say two']);
    expect(c.outgoing.first.sending, Sending.taken);
    source.reply(const TinkerFault('busy'));
    await settle(tester);
    expect(c.outgoing.last.sending, Sending.failed);
    expect(c.outgoing.last.fault?.name, 'busy');

    expect(talk.say('字' * 10923), false);
    expect(talk.remark, Remark.tooLong);
    expect(talk.say('字' * 10922), true);
    expect(talk.remark, null);
    await settle(tester);
    source.reply('m2');
  });

  on('words are for the conversation they were written in', (tester) async {
    // None yet: nobody to say it to.
    talk.say('early');
    await settle(tester);
    expect(source.calls, isEmpty);
    expect(c.outgoing.single.fault, TinkerFault.unreachable);
    talk.takeBack(c.outgoing.single);

    source.now.welcome('a');
    await settle(tester);
    talk
      ..say('one')
      ..say('two');
    await settle(tester);
    // The device is someone else's now, and another conversation comes in
    // while the second waits for the first.
    source.now.items.close().ignore();
    await settle(tester);
    await settle(tester, const Duration(seconds: 1));
    source.now.welcome('b');
    await settle(tester);
    source.reply('m1');
    await settle(tester);
    expect(source.logs, ['a', 'a']);
    final opened = source.follows.length;
    source.reply(const TinkerFault('not_found'));
    await settle(tester);
    expect(c.outgoing.last.sending, Sending.failed);
    expect(source.follows, hasLength(opened + 1), reason: 'it looks at once');
    // Said again, with that one on the screen, it is for that one.
    source.now.welcome('b');
    await settle(tester);
    talk.sayAgain(c.outgoing.last);
    await settle(tester);
    expect(source.logs.last, 'b');
    source.reply('m2');
  });

  on('words that may have arrived are looked for, and not said again', (
    tester,
  ) async {
    source.now.welcome('a');
    await settle(tester);
    talk.say('one');
    await settle(tester);
    source.reply(const TinkerFault('storage'));
    await settle(tester);
    final words = c.outgoing.single;
    expect((words.sending, words.looked), (Sending.unsure, false));
    // It looks at once.
    expect(source.follows, hasLength(2));
    expect(source.follows.first.left, true);
    source.now.welcome('a');
    await settle(tester);
    expect(words.looked, true);
    expect(source.calls, ['say one']);

    talk.sayAgain(words);
    await settle(tester);
    expect(source.calls, ['say one', 'say one']);
    expect(c.outgoing, hasLength(1));
    // No reply at all is no different.
    await settle(tester, const Duration(seconds: 30));
    expect(c.outgoing.single.sending, Sending.unsure);
    expect(talk.takeBack(c.outgoing.single), 'one');
    expect(c.outgoing, isEmpty);
  });

  Future<Asked> asked(WidgetTester tester) async {
    source.now.welcome('a');
    source.now.event(1, 'turn', {'turn': 't1', 'text': ''});
    source.now.event(2, 'question', {'question': 'q1', 'turn': 't1'});
    await settle(tester);
    return c.questions.single;
  }

  on('an answer names the log its question is of', (tester) async {
    final question = await asked(tester);
    unawaited(talk.answer(question, allow: true));
    unawaited(talk.answer(question, allow: false));
    expect(source.calls, ['answer a q1 true']);
    expect(question.sent, true);
    source.reply('');
    await settle(tester);
    // The event says that it is settled.
    expect(c.questions, hasLength(1));
    source.now.event(3, 'answered', {'question': 'q1', 'answer': 'allow'});
    await settle(tester);
    expect(question.settled, Settled.allow);
  });

  on('an answer that did not arrive can be given again', (tester) async {
    final question = await asked(tester);
    unawaited(talk.answer(question, allow: true));
    source.reply(Exception('the link broke'));
    await settle(tester);
    expect((question.sent, question.failed), (null, true));
    unawaited(talk.answer(question, allow: false));
    expect((question.sent, question.failed), (false, false));
    expect(source.calls.last, 'answer a q1 false');
    source.reply('');
  });

  on('an answer that came too late changes nothing', (tester) async {
    final question = await asked(tester);
    unawaited(talk.answer(question, allow: true));
    source.reply(const TinkerFault('not_found'));
    await settle(tester);
    expect(talk.remark, Remark.over);
    expect(question.settled, Settled.gone);
    expect(c.questions, isEmpty);
    // It reads what is there now.
    expect((source.now.log, source.now.since), ('a', 2));
    source.now.welcome('b', last: 1);
    source.now.event(1, 'question', {'question': 'q1', 'turn': 't1'});
    await settle(tester);
    expect(c.questions.single.id, (log: 'b', name: 'q1'));
    expect(c.questions.single.sent, null);
    expect(talk.remark, Remark.over);
    // An answer to the old one does not touch the new one.
    await talk.answer(question, allow: true);
    expect(source.calls, hasLength(1));
  });

  on('a turn is stopped', (tester) async {
    await asked(tester);
    unawaited(talk.stop());
    unawaited(talk.stop());
    expect(source.calls, ['stop a t1']);
    expect(c.stopping, true);
    source.reply(Exception('the link broke'));
    await settle(tester);
    expect((c.stopping, c.stopFailed), (false, true));
    unawaited(talk.stop());
    expect((c.stopping, c.stopFailed), (true, false));
    source.reply(const TinkerFault('not_found'));
    await settle(tester);
    expect((c.stopping, c.stopFailed), (false, false));
    expect(source.follows, hasLength(2));
    source.now.welcome('a', last: 3);
    source.now.event(3, 'ended', {'turn': 't1', 'how': 'stopped', 'text': ''});
    await settle(tester);
    expect(c.running, null);
    await talk.stop();
    expect(source.calls, hasLength(2));
  });
}

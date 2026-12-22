import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_view/src/conversation.dart';
import 'package:tinker_view/src/plain.dart';
import 'package:tinker_view/src/source.dart';

void main() {
  late Conversation c;
  var n = 0;

  void welcome({String log = 'a', int last = 0, int missed = 0}) =>
      c.welcome({'log': log, 'last': last, 'missed': missed});

  void event(String kind, [Map<String, Object?> fields = const {}]) =>
      c.happened({'n': ++n, 'at': 1000 + n, 'kind': kind, ...fields});

  /// The entries, a word or two each.
  List<String> shown() => [
    for (final e in c.entries)
      switch (e) {
        PersonSaid(:final text) => 'person $text',
        TinkerSaid(:final text, :final cut) => 'tinker $text${cut ? '…' : ''}',
        Doing(:final tool, :final detail) => 'doing $tool $detail',
        Refused(:final tool, :final why) => 'refused $tool $why',
        Asked(:final tool, :final settled) => 'asked $tool ${settled?.name}',
        Stopped() => 'stopped',
        Failed(:final why) => 'failed $why',
        Notice(:final text) => 'notice $text',
      },
  ];

  setUp(() {
    n = 0;
    c = Conversation();
    welcome();
  });

  test('a turn is told in the order it happened', () {
    event('turn', {'turn': 't1', 'message': 'm1', 'text': 'hello'});
    expect(c.running, (log: 'a', name: 't1'));
    event('doing', {'turn': 't1', 'tool': 'Read', 'detail': 'a.txt'});
    event('remark', {'turn': 't1', 'text': 'I look.'});
    event('refused', {
      'turn': 't1',
      'tool': 'Bash',
      'detail': 'rm',
      'why': 'a rule',
    });
    event('notice', {'text': 'signed out'});
    event('ended', {'turn': 't1', 'how': 'done', 'text': 'It is', 'cut': true});
    expect(shown(), [
      'person hello',
      'doing Read a.txt',
      'tinker I look.',
      'refused Bash a rule',
      'notice signed out',
      'tinker It is…',
    ]);
    expect(c.running, null);
    expect(c.entries.first.at, 1001);
  });

  test('a turn the assistant began by itself shows no words of the person', () {
    event('turn', {'turn': 't1', 'text': 'the hour'});
    expect(shown(), isEmpty);
    expect(c.running?.name, 't1');
    event('ended', {'turn': 't1', 'how': 'stopped', 'text': ''});
    event('turn', {'turn': 't2', 'text': ''});
    event('ended', {'turn': 't2', 'how': 'failed', 'text': '', 'why': 'full'});
    expect(shown(), ['stopped', 'failed full']);
  });

  test('a message waits, then is worked on', () {
    event('queued', {'message': 'm2', 'text': 'and then'});
    expect(c.waiting.single.text, 'and then');
    event('turn', {'turn': 't2', 'message': 'm2', 'text': 'and then'});
    expect(c.waiting, isEmpty);
    expect(shown(), ['person and then']);
  });

  test('a question waits until it is answered or its turn is over', () {
    for (final q in ['q1', 'q2', 'q3']) {
      event('question', {
        'question': q,
        'turn': 't1',
        'tool': q,
        'detail': 'x',
        'cut': q == 'q2',
      });
    }
    expect(c.questions.map((q) => q.cut), [false, true, false]);
    expect(c.questions.first.id, (log: 'a', name: 'q1'));
    event('answered', {'question': 'q1', 'answer': 'allow'});
    event('answered', {'question': 'q2', 'answer': 'deny'});
    expect(c.questions.single.tool, 'q3');
    event('ended', {'turn': 't1', 'how': 'done', 'text': ''});
    expect(c.questions, isEmpty);
    expect(shown(), ['asked q1 allow', 'asked q2 deny', 'asked q3 gone']);
  });

  test('what is not known is passed over, and what came is not read twice', () {
    event('unheard', {'text': 'la'});
    event('remark', {'text': 7});
    c.happened({'n': 1, 'kind': 'remark', 'text': 'again'});
    c.happened({'kind': 'remark', 'text': 'no number'});
    expect(shown(), ['tinker ']);
    expect(c.place, (log: 'a', since: 2));
  });

  test('another log, or something missed, is read anew', () {
    event('question', {'question': 'q1', 'turn': 't1'});
    welcome();
    expect(c.questions, hasLength(1));
    welcome(last: 9, missed: 3);
    expect(c.questions, isEmpty);
    expect(c.letGo, true);
    expect(c.catchingUp, true);
    expect(c.place, (log: 'a', since: 0));
    n = 8;
    event('remark', {'text': 'the last'});
    expect(c.catchingUp, false);
    welcome(log: 'b');
    expect(shown(), isEmpty);
    expect(c.letGo, false);
    expect(c.place, (log: 'b', since: 0));
    expect(c.reading, 3);
  });

  test('a conversation that stopped is still so on the next stream', () {
    event('down', {'error': 'no_conversation', 'why': 'it ended'});
    const down = Down(TinkerFault('no_conversation', 'it ended'));
    expect(c.link, down);
    welcome();
    expect(c.link, down);
    event('up');
    expect(c.link, isA<Up>());
    event('down', {'error': 'x', 'why': ''});
    welcome(log: 'b');
    expect(c.link, isA<Up>());
  });

  test('words are shown once, whichever comes first, reply or event', () {
    final first = c.saying('one');
    c.taken(first, 'm1');
    expect(c.outgoing.single.sending, Sending.taken);
    event('turn', {'turn': 't1', 'message': 'm1', 'text': 'one'});
    expect(c.outgoing, isEmpty);

    final second = c.saying('two');
    event('queued', {'message': 'm2', 'text': 'two'});
    expect(c.outgoing, isEmpty);
    c.taken(second, 'm2');
    expect(c.outgoing, isEmpty);
    // The same words again are another message.
    c.saying('two');
    event('turn', {'turn': 't2', 'message': 'm2', 'text': 'two'});
    expect(c.outgoing, hasLength(1));
  });

  test('words are looked for in the conversation before they can be said '
      'again', () {
    final words = c.saying('one');
    c.lost(words);
    expect((words.sending, words.looked), (Sending.unsure, false));
    welcome(last: 2);
    expect(words.looked, false);
    event('remark', {'text': 'x'});
    expect(words.looked, false);
    event('remark', {'text': 'y'});
    expect(words.looked, true);
    // They were there all along.
    event('queued', {'message': 'm1', 'text': 'one'});
    expect(c.outgoing, isEmpty);
  });

  test('words the conversation went on without did not arrive', () {
    final lost = c.saying('one');
    final refused = c.saying('two');
    c.lost(lost);
    c.lost(refused, const TinkerFault('busy'));
    final last = c.saying('three');
    c.taken(last, 'm1');
    event('turn', {'turn': 't1', 'message': 'm1', 'text': 'three'});
    expect(lost.sending, Sending.missing);
    expect(refused.sending, Sending.failed);
  });

  test('a program that began anew may have lost what it took', () {
    final words = c.saying('one');
    c.taken(words, 'm1');
    welcome(log: 'b');
    expect((words.sending, words.looked), (Sending.unsure, true));
    // Its first message is another one, though it has the same name.
    event('turn', {'turn': 't1', 'message': 'm1', 'text': 'other'});
    expect(c.outgoing.single, words);
  });

  test('the oldest entries go, and the others keep their numbers', () {
    for (var i = 0; i < Conversation.maxEntries + 2; i++) {
      event('remark', {'text': '$i'});
    }
    expect(c.entries, hasLength(Conversation.maxEntries));
    expect(c.first, 2);
    expect(c.letGo, true);
    expect(shown().first, 'tinker 2');
  });

  test('a command shows what it hides', () {
    expect(
      undisguised('rm \u202Etxt.a\u200B\u0007\u{E0041}\u2028 ok\n\tb 你好'),
      'rm [U+202E]txt.a[U+200B][U+0007][U+E0041][U+2028] ok\n\tb 你好',
    );
  });
}

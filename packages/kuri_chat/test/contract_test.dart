// The contract: every sample of the service's own is read, and everything is
// asked as it is written there.

import 'dart:io';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_chat/src/api.dart';
import 'package:kuri_chat/src/blocks.dart';
import 'package:kuri_chat/src/strings.dart';
import 'package:kuri_shell/kuri_shell.dart';

const group = 'group_4717499af696539679e9703a9b5f86ba';
const direct = 'direct_968528717898afac82bb753db3eacad6';

/// The samples that were looked at.
final read = <String>{};

Object? golden(String name) {
  read.add(name);
  final bytes = File('test/golden/$name.cbor').readAsBytesSync();
  return cbor.decode(bytes).toObject();
}

/// Answers with a sample, and keeps what it was asked.
class Golden implements Backend {
  Golden(this.reply);
  final String reply;
  late String method;
  late Map<Object?, Object?> args;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    expect(contract, 'chat/1');
    this.method = method;
    this.args = args! as Map;
    return golden(reply);
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    expect((contract, method, args), ('chat/1', 'chat.follow', null));
    final said = {...golden(reply)! as Map<Object?, Object?>};
    final kind = said.remove('event')! as String;
    return Stream.value(
      Event(resume: '${said.remove('cursor')}', kind: kind, data: said),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What [ask] reads from the sample of its reply, once it is seen to have
/// asked as the sample of its arguments does.
Future<T> asks<T>(
  String sample,
  Future<T> Function(ChatClient chat) ask, {
  List<String> without = const [],
}) async {
  final [method, ...rest] = sample.split('/');
  final tail = rest.isEmpty ? '' : '.${rest.single}';
  final home = Golden('$method.reply$tail');
  final said = await ask(ChatClient(home));
  final args = golden('$method.args$tail')! as Map<Object?, Object?>;
  expect(home.method, 'chat.$method');
  // Null is as good as left out, and how many come at most is ours to say.
  expect(args.keys, containsAll(home.args.keys));
  bool counts(Object? key, Object? value) =>
      value != null && !without.contains(key);
  expect(
    {
      for (final MapEntry(:key, :value) in home.args.entries)
        if (value != null && (key != 'limit' || args['limit'] != null))
          key: value,
    },
    {
      for (final MapEntry(:key, :value) in args.entries)
        if (counts(key, value)) key: value,
    },
  );
  return said;
}

const asked = [
  Call('helper'),
  Words(' 星期六會下雨嗎？'),
  CallAll(),
  Link('https://example.org/map', text: '路線'),
  Link('https://example.org/weather'),
  Code('date -d saturday', language: 'sh'),
  Code('Sat'),
];

void main() {
  test('conversations are begun, and people come and go', () async {
    final pair = await asks('direct', (c) => c.direct('bo'));
    expect(
      (pair.id, pair.kind, pair.name),
      (direct, ConversationKind.direct, ''),
    );
    expect(pair.members, ['ana', 'bo']);
    expect((pair.keeper, pair.last), (null, null));

    // A new group is not described here.
    final made = await asks(
      'group',
      (c) => c.group(id: 'g1', name: '週末爬山', members: ['bo']),
      without: ['description'],
    );
    expect((made.id, made.isGroup, made.name), (group, true, '週末爬山'));
    expect((made.description, made.keeper), ('星期六早上出發', 'ana'));
    expect(made.active.millisecondsSinceEpoch, 1767225601000);

    final more = await asks(
      'add',
      (c) => c.add(group, id: 'g2', members: ['helper']),
    );
    expect(more.members, ['ana', 'bo', 'helper']);

    final fewer = await asks(
      'remove',
      (c) => c.remove(group, id: 'g3', members: ['bo']),
    );
    expect(fewer!.members, ['ana', 'helper']);
    // What was last said is a file, which is not shown yet.
    expect(fewer.last!.blocks, const [Words('山頂'), Unknown(), Unknown()]);
    expect(
      await asks(
        'remove/left',
        (c) => c.remove(group, id: 'g4', members: ['helper']),
      ),
      isNull,
    );
  });

  test('conversations are listed, looked at and read', () async {
    final page = await asks('list', (c) => c.list(limit: 1));
    expect(page.conversations.single.unread, 1);
    expect(page.conversations.single.last!.recalled, isTrue);
    expect(page.next, '1767225607000.$group');
    final rest = await asks('list/after', (c) => c.list(after: page.next));
    expect((rest.conversations.single.id, rest.next), (direct, null));

    final one = await asks('get', (c) => c.get(group));
    expect((one.unread, one.place), (2, '12'));
    expect((await asks('read', (c) => c.read(group, 'm2'))).unread, 1);
  });

  test('messages are read, back and on', () async {
    final all = await asks('messages', (c) => c.messages(group));
    final [first, answer, edited, recalled] = all.messages;
    expect((first.id, first.by), ('m1', 'ana'));
    expect(first.blocks, asked);
    expect(first.at.millisecondsSinceEpoch, 1767225603000);
    expect(first.calls, {'helper'});
    expect(first.callsAll, isTrue);
    expect((answer.replyTo, answer.edited), ('m1', false));
    final Reaction(:emoji, :count, :mine, :by) = answer.reactions.single;
    expect((emoji, count, mine), ('👍', 2, true));
    expect(by, ['bo', 'ana']);
    expect((edited.edited, edited.recalled), (true, false));
    expect(recalled.recalled, isTrue);
    expect(recalled.blocks, isEmpty);

    final newest = await asks(
      'messages/newest',
      (c) => c.messages(group, limit: 1),
    );
    expect(newest.messages.single.id, 'm4');
    final before = await asks(
      'messages/before',
      (c) => c.messages(group, before: newest.before, limit: 2),
    );
    expect([for (final m in before.messages) m.id], ['m2', 'm3']);

    final changes = await asks(
      'changes',
      (c) => c.changes(group, after: '2', limit: 2),
    );
    expect([for (final m in changes.messages) m.id], ['m1', 'm2']);
    expect((changes.after, changes.more), ('4', true));
    final last = await asks(
      'changes/rest',
      (c) => c.changes(group, after: changes.after),
    );
    expect([for (final m in last.messages) m.id], ['m3', 'm4', 'm2']);
    expect(last.more, isFalse);
  });

  test('messages are written, changed and taken back', () async {
    final said = await asks(
      'say',
      (c) => c.say(group, id: 'm1', blocks: asked),
    );
    expect(said.blocks, asked);
    final answer = await asks(
      'say/answer',
      (c) =>
          c.say(group, id: 'm2', blocks: const [Words('會，帶傘。')], replyTo: 'm1'),
    );
    expect(answer.replyTo, 'm1');
    final edited = await asks(
      'edit',
      (c) =>
          c.edit(group, id: 'e1', message: 'm3', blocks: const [Words('早上八點')]),
    );
    expect(edited.edited, isTrue);
    final gone = await asks(
      'recall',
      (c) => c.recall(group, id: 'r1', message: 'm4'),
    );
    expect(gone.recalled, isTrue);
    for (final (sample, id, emoji, on) in [
      ('react', 'x2', '👍', true),
      ('react/off', 'x4', '🌧️', false),
    ]) {
      final m = await asks(
        sample,
        (c) => c.react(group, id: id, message: 'm2', emoji: emoji, on: on),
      );
      expect(m.reactions.single.count, 2, reason: sample);
    }
  });

  test('what changes is told', () async {
    final now = await ChatClient(
      Golden('follow.event.conversation'),
    ).follow().single;
    expect(
      now,
      isA<Changed>().having((e) => e.conversation.id, 'id', direct).having(
        (e) => e.conversation.last!.blocks,
        'last',
        const [Words('你也來嗎？')],
      ),
    );
    expect(
      await ChatClient(Golden('follow.event.left')).follow().single,
      isA<Left>().having((e) => e.conversation, 'conversation', group),
    );
  });

  test('of a newer home, what is not known is passed over or named', () async {
    final page = await ChatClient(
      Golden('later.messages.reply'),
    ).messages(group);
    expect(page.messages.first.blocks, [...asked, const Unknown()]);
    expect(page.messages, hasLength(greaterThan(1)));
    // Files are not sent from here yet; one that was is there, unnamed.
    final sent = await ChatClient(
      Golden('say.reply.files'),
    ).say(group, id: 'm', blocks: const []);
    expect(sent.blocks.last, isA<Unknown>());
    expect(
      await ChatClient(Golden('later.follow.event')).follow().toList(),
      isEmpty,
    );
  });

  test('what is said of a refusal is of one there is', () {
    // `not_found: what is said to people`.
    String code(Object? fault) => (fault! as String).split(':').first;
    final there = {
      for (final fault in golden('faults')! as List<Object?>) code(fault),
    };
    for (final words in [ChatStrings.en, ChatStrings.zh]) {
      // Kuri Link's own, for whoever is not let in at all.
      expect(there, containsAll({...words.troubles.keys}..remove('denied')));
      expect(
        words.why(BackendError(code(golden('later.fault')))),
        words.trouble,
        reason: 'one nobody knows yet',
      );
    }
  });

  // The last: it looks back at the others.
  test('no sample is left out', () {
    final all = {
      for (final file in Directory('test/golden').listSync())
        if (file.uri.pathSegments.last case final name
            when name.endsWith('.cbor'))
          name.substring(0, name.length - '.cbor'.length),
    };
    expect(all.difference(read), {'say.args.files'});
  });
}

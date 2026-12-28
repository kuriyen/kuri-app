// A home's chat, made up for the tests: the rules of kuri-dot's that the page
// leans on, for as many dots as there are, each with a backend of its own.

import 'dart:async';

import 'package:kuri_shell/kuri_shell.dart';

class FakeChat {
  FakeChat({this.perPage = 50});

  /// The most messages, conversations or changes in one answer.
  int perPage;
  final conversations = <String, FakeConversation>{};
  final _at = <String, FakeChatBackend>{};
  int _clock = DateTime(2026, 12, 14, 9).millisecondsSinceEpoch;
  int _made = 0;

  /// Lets time go by between messages.
  void later(Duration time) => _clock += time.inMilliseconds;
  int get now => _clock += 1000;

  FakeChatBackend at(String dot) => _at[dot] ??= FakeChatBackend._(this, dot);

  String direct(String a, String b) {
    final id = 'direct_${([a, b]..sort()).join('_')}';
    conversations[id] ??= FakeConversation(id, 'direct', '', {a, b}, null, now);
    return id;
  }

  String group(String name, List<String> members, {String? id}) {
    final c = FakeConversation(
      id ?? 'group_${++_made}',
      'group',
      name,
      {...members},
      members.first,
      now,
    );
    conversations[c.id] = c;
    tell(c.id);
    return c.id;
  }

  /// [by] says [text], or [blocks].
  String say(
    String conversation,
    String by,
    String text, {
    String? id,
    List<Map<String, Object?>>? blocks,
    String? replyTo,
  }) {
    final c = conversations[conversation]!;
    final m = FakeMessage(
      id ?? 'm${++_made}',
      by,
      now,
      blocks ??
          [
            {'type': 'text', 'text': text},
          ],
      replyTo,
    );
    // Written once, however often it is sent.
    if (c.messages.any((x) => x.id == m.id)) return m.id;
    c
      ..messages.add(m)
      ..log.add(m.id);
    tell(conversation);
    return m.id;
  }

  void change(
    String conversation,
    String message,
    void Function(FakeMessage) to,
  ) {
    final c = conversations[conversation]!;
    to(c.messages.firstWhere((m) => m.id == message));
    c.log.add(message);
    tell(conversation);
  }

  void edit(String conversation, String message, String text) =>
      change(conversation, message, (m) {
        m
          ..blocks = [
            {'type': 'text', 'text': text},
          ]
          ..edits += 1;
      });

  void react(String conversation, String by, String message, String emoji) =>
      change(conversation, message, (m) => (m.reactions[emoji] ??= {}).add(by));

  void leave(String conversation, String dot) {
    conversations[conversation]!.members.remove(dot);
    _at[dot]?._emit('left', {'conversation': conversation});
    tell(conversation);
  }

  /// Whether the page with the first message says that none is before it,
  /// rather than an empty one after it.
  bool namesStart = false;

  /// Whether it names a place before its first message too, for ever.
  bool endless = false;

  /// Whether anyone is told: without, much happens before the next word of
  /// it, as on a line that was cut.
  bool tells = true;

  /// Tells those in it how it is now.
  void tell(String conversation) {
    if (!tells) return;
    final c = conversations[conversation]!;
    for (final dot in c.members) {
      _at[dot]?._emit('conversation', {'conversation': c.seen(dot)});
    }
  }
}

class FakeMessage {
  FakeMessage(this.id, this.by, this.at, this.blocks, this.replyTo);
  final String id;
  final String by;
  final int at;
  List<Map<String, Object?>> blocks;
  final String? replyTo;
  int edits = 0;
  bool recalled = false;
  final reactions = <String, Set<String>>{};

  Map<String, Object?> seen(String conversation, String dot) => {
    'id': id,
    'conversation': conversation,
    'by': by,
    'at': at,
    'blocks': recalled
        ? const <Object?>[]
        : [
            for (final b in blocks) {...b},
          ],
    'mentions': {
      'dots': [
        for (final b in blocks)
          if (b['type'] == 'mention') b['dot'],
      ],
      'all': blocks.any((b) => b['type'] == 'mention_all'),
    },
    'reply_to': replyTo,
    'thread': replyTo,
    'edits': edits,
    'edited_at': edits > 0 ? at : null,
    'recalled': recalled,
    'reactions': [
      if (!recalled)
        for (final MapEntry(key: emoji, value: by) in reactions.entries)
          if (by.isNotEmpty)
            {
              'emoji': emoji,
              'count': by.length,
              'mine': by.contains(dot),
              'by': [...by.take(10)],
            },
    ],
  };
}

class FakeConversation {
  FakeConversation(
    this.id,
    this.kind,
    this.name,
    this.members,
    this.keeper,
    this.madeAt,
  );
  final String id;
  final String kind;
  final String name;
  final Set<String> members;
  final String? keeper;
  final int madeAt;
  final messages = <FakeMessage>[];

  /// The message each entry touched.
  final log = <String>[];

  /// How many messages each has read.
  final read = <String, int>{};

  int get active => messages.lastOrNull?.at ?? madeAt;

  Map<String, Object?> seen(String dot) => {
    'id': id,
    'kind': kind,
    'name': name,
    'description': '',
    'members': [...members],
    'made_by': members.firstOrNull ?? '',
    'keeper': keeper,
    'made_at': madeAt,
    'last': messages.lastOrNull?.seen(id, dot),
    'unread': messages.skip(read[dot] ?? 0).where((m) => m.by != dot).length,
    'place': '${log.length}',
  };
}

/// Chat as one dot reaches it.
class FakeChatBackend implements Backend {
  FakeChatBackend._(this._chat, this.dot);

  final FakeChat _chat;
  final String dot;

  /// What was asked, in order.
  final asked = <(String method, Map<String, Object?> args)>[];

  /// Method → what refuses it, until it is taken away.
  final fails = <String, BackendError>{};

  /// Method → what its answer waits for. What it answers is made before: so
  /// an answer held is the one that was true when it was asked.
  final holds = <String, Completer<void>>{};

  /// Whether following says `ready`; a home out of reach does not.
  bool ready = true;

  final _following = <StreamController<Event>>[];
  int _told = 0;

  int count(String method) => asked.where((a) => a.$1 == method).length;
  Map<String, Object?> last(String method) =>
      asked.lastWhere((a) => a.$1 == method).$2;

  void _emit(String kind, Map<String, Object?> data) {
    checkValue(data);
    for (final to in [..._following]) {
      to.add(Event(resume: '${++_told}', kind: kind, data: data));
    }
  }

  /// Ends following for a reason of chat's own.
  void end(String code) {
    for (final to in [..._following]) {
      to
        ..addError(BackendError(code))
        ..close();
    }
    _following.clear();
  }

  int get following => _following.length;

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    if ((contract, method) != ('chat/1', 'chat.follow')) {
      throw ArgumentError('$contract $method');
    }
    late final StreamController<Event> to;
    to = StreamController(
      onListen: () {
        asked.add((method, const {}));
        if (fails[method] case final e?) {
          to
            ..addError(e)
            ..close();
          return;
        }
        if (!ready) return;
        _following.add(to);
        to.add(Event(resume: '$_told', kind: 'ready', data: const {}));
      },
      onCancel: () => _following.remove(to),
    );
    return to.stream;
  }

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    if (contract != 'chat/1') throw BackendError('undeclared', message: method);
    checkValue(args);
    final said = (args! as Map).cast<String, Object?>();
    asked.add((method, said));
    if (fails[method] case final e?) throw e;
    final answer = _answer(method, said);
    checkValue(answer);
    await holds[method]?.future;
    // The way an answer comes over the wire: on its own, and not as part of
    // what is there now.
    return answer;
  }

  FakeConversation _in(Object? id) {
    final c = _chat.conversations[id];
    if (c == null || !c.members.contains(dot)) {
      throw const BackendError('not_found');
    }
    return c;
  }

  Object? _answer(String method, Map<String, Object?> args) {
    int limit() => switch (args['limit']) {
      final int n when n < _chat.perPage => n,
      _ => _chat.perPage,
    };
    switch (method) {
      case 'chat.list':
        final mine = [
          for (final c in _chat.conversations.values)
            if (c.members.contains(dot)) c,
        ]..sort((a, b) => b.active - a.active);
        final from = int.parse(args['after'] as String? ?? '0');
        final to = from + limit();
        return {
          'conversations': [
            for (final c in mine.skip(from).take(limit())) c.seen(dot),
          ],
          'next': to < mine.length ? '$to' : null,
        };
      case 'chat.get':
        return _in(args['conversation']).seen(dot);
      case 'chat.direct':
        final id = _chat.direct(dot, args['with']! as String);
        _chat.tell(id);
        return _in(id).seen(dot);
      case 'chat.group':
        final id = 'group_${args['id']}';
        if (!_chat.conversations.containsKey(id)) {
          _chat.group(args['name']! as String, [
            dot,
            ...(args['members']! as List).cast<String>(),
          ], id: id);
        }
        return _in(id).seen(dot);
      case 'chat.add':
        final c = _in(args['conversation']);
        c.members.addAll((args['members']! as List).cast<String>());
        _chat.tell(c.id);
        return c.seen(dot);
      case 'chat.remove':
        final c = _in(args['conversation']);
        for (final out in (args['members']! as List).cast<String>()) {
          if (out != dot && c.keeper != dot) {
            throw const BackendError('not_keeper');
          }
          _chat.leave(c.id, out);
        }
        return {'conversation': c.members.contains(dot) ? c.seen(dot) : null};
      case 'chat.messages':
        final c = _in(args['conversation']);
        final to = switch (args['before']) {
          final String before => int.parse(before),
          _ => c.messages.length,
        };
        final from = (to - limit()).clamp(0, to);
        final page = c.messages.sublist(from, to);
        return {
          'messages': [for (final m in page) m.seen(c.id, dot)],
          'before': _chat.endless
              ? '$from'
              : page.isEmpty || (from == 0 && _chat.namesStart)
              ? null
              : '$from',
          'after': page.isEmpty ? null : '$to',
        };
      case 'chat.changes':
        final c = _in(args['conversation']);
        final after = int.parse(args['after']! as String);
        final news = c.log.skip(after).take(limit()).toList();
        final to = after + news.length;
        return {
          'messages': [
            for (final id in {...news})
              c.messages.firstWhere((m) => m.id == id).seen(c.id, dot),
          ],
          'after': '$to',
          'more': to < c.log.length,
        };
      case 'chat.say':
        final c = _in(args['conversation']);
        final id = _chat.say(
          c.id,
          dot,
          '',
          id: args['id']! as String,
          blocks: [
            for (final b in args['blocks']! as List)
              (b as Map).cast<String, Object?>(),
          ],
          replyTo: args['reply_to'] as String?,
        );
        return c.messages.firstWhere((m) => m.id == id).seen(c.id, dot);
      case 'chat.edit' || 'chat.recall' || 'chat.react':
        final c = _in(args['conversation']);
        final id = args['message']! as String;
        _chat.change(c.id, id, (m) {
          if (method != 'chat.react' && m.by != dot) {
            throw const BackendError('not_yours');
          }
          switch (method) {
            case 'chat.edit':
              m
                ..blocks = [
                  for (final b in args['blocks']! as List)
                    (b as Map).cast<String, Object?>(),
                ]
                ..edits += 1;
            case 'chat.recall':
              m.recalled = true;
            case _:
              final by = m.reactions[args['emoji']! as String] ??= {};
              args['on']! as bool ? by.add(dot) : by.remove(dot);
          }
        });
        return c.messages.firstWhere((m) => m.id == id).seen(c.id, dot);
      case 'chat.read':
        final c = _in(args['conversation']);
        final at = c.messages.indexWhere((m) => m.id == args['message']) + 1;
        if (at > (c.read[dot] ?? 0)) c.read[dot] = at;
        _chat.tell(c.id);
        return c.seen(dot);
    }
    throw BackendError('no_such_method', message: method);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// Who they are, in a home of four.
class FakeHousehold implements Who {
  FakeHousehold(this.id);

  final String id;

  static const dots = {
    'ana': Dot(id: 'ana', name: 'Ana'),
    'bo': Dot(id: 'bo', name: 'Bo'),
    'cy': Dot(id: 'cy', name: 'Cy'),
    'ana.helper': Dot(
      id: 'ana.helper',
      name: 'Helper',
      kind: DotKind.agent,
      agentOf: 'ana',
    ),
  };

  @override
  Dot get me => dots[id]!;

  @override
  Stream<Dot?> get changes => Stream.value(me);

  @override
  bool may(String action, {String? on}) => true;

  @override
  Future<Map<String, Dot>> named(Iterable<String> ids) async => {
    for (final id in ids)
      id: dots[id] ?? Dot(id: id, name: 'Someone who left', gone: true),
  };

  /// How many are given at once, and whether the rest has a page of its own.
  int most = 1000;
  bool pages = true;

  @override
  Future<({List<Dot> dots, String? next, bool more})> reachable(
    String query, {
    String? cursor,
  }) async {
    final all = [
      for (final dot in dots.values)
        if (dot.id != id &&
            dot.name.toLowerCase().contains(query.toLowerCase()))
          dot,
    ];
    final from = int.parse(cursor ?? '0'), more = all.length > from + most;
    return (
      dots: [...all.skip(from).take(most)],
      next: more && pages ? '${from + most}' : null,
      more: more,
    );
  }
}

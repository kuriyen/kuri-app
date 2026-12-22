// The home's chat as its service tells it: kuri-dot's contract
// (chat/src/api.rs, chat/src/blocks.rs), its answers read into the types here,
// and its refusals as they come, each a BackendError.

import 'dart:math';

import 'package:kuri_shell/kuri_shell.dart';

import 'blocks.dart';

/// The contract of chat's service.
const chatContract = 'chat/1';

BackendError _bad(String what) =>
    BackendError('bad_answer', message: 'chat said $what');

/// What `key` of `said` holds. A test and not a cast: the web drops casts.
T _need<T>(Map<Object?, Object?> said, String key) => switch (said[key]) {
  final T value => value,
  final other => throw _bad('$key as ${other.runtimeType}'),
};

Map<Object?, Object?> _map(Object? said) => switch (said) {
  final Map<Object?, Object?> map => map,
  _ => throw _bad('${said.runtimeType} for a map'),
};

List<T> _all<T>(
  Map<Object?, Object?> said,
  String key,
  T Function(Object? item) read,
) => [for (final item in _need<List<Object?>>(said, key)) read(item)];

String _text(Object? said) =>
    said is String ? said : throw _bad('${said.runtimeType} for a text');

DateTime _time(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

enum ConversationKind { direct, group }

/// A conversation, as the one asking sees it.
final class Conversation {
  const Conversation({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.members,
    required this.keeper,
    required this.madeAt,
    required this.last,
    required this.unread,
    required this.place,
  });

  factory Conversation.read(Object? said) {
    final map = _map(said);
    return Conversation(
      id: _need(map, 'id'),
      kind: _need<String>(map, 'kind') == 'direct'
          ? ConversationKind.direct
          : ConversationKind.group,
      name: _need(map, 'name'),
      description: _need(map, 'description'),
      members: _all(map, 'members', _text),
      keeper: _need(map, 'keeper'),
      madeAt: _time(_need(map, 'made_at')),
      last: map['last'] == null ? null : Message.read(map['last']),
      unread: _need(map, 'unread'),
      place: _need(map, 'place'),
    );
  }

  final String id;
  final ConversationKind kind;

  /// A group's; empty for a direct one, which is called after whoever the
  /// other is.
  final String name;
  final String description;

  /// The ids of the dots in it.
  final List<String> members;

  /// Who may take others out of a group.
  final String? keeper;
  final DateTime madeAt;
  final Message? last;

  /// How many of the others' messages were not read.
  final int unread;

  /// Where it is now. The same as before says that nothing in it is new.
  final String place;

  bool get isGroup => kind == ConversationKind.group;

  /// When something was last said in it.
  DateTime get active => last?.at ?? madeAt;
}

/// A message, as it reads now.
final class Message {
  const Message({
    required this.id,
    required this.by,
    required this.at,
    required this.blocks,
    this.calls = const {},
    this.callsAll = false,
    this.replyTo,
    this.edited = false,
    this.recalled = false,
    this.reactions = const [],
  });

  factory Message.read(Object? said) {
    final map = _map(said);
    final mentions = _map(map['mentions']);
    return Message(
      id: _need(map, 'id'),
      by: _need(map, 'by'),
      at: _time(_need(map, 'at')),
      blocks: _all(map, 'blocks', Block.read),
      calls: _all(mentions, 'dots', _text).toSet(),
      callsAll: _need(mentions, 'all'),
      replyTo: _need(map, 'reply_to'),
      edited: _need<int>(map, 'edits') > 0,
      recalled: _need(map, 'recalled'),
      reactions: _all(map, 'reactions', Reaction.read),
    );
  }

  final String id;
  final String by;
  final DateTime at;

  /// None once it is recalled.
  final List<Block> blocks;

  /// The dots it calls by name, and whether it calls everyone.
  final Set<String> calls;
  final bool callsAll;

  /// The message it answers.
  final String? replyTo;
  final bool edited;
  final bool recalled;
  final List<Reaction> reactions;
}

/// The reactions to a message with one emoji.
final class Reaction {
  const Reaction({
    required this.emoji,
    required this.count,
    required this.mine,
    required this.by,
  });

  factory Reaction.read(Object? said) {
    final map = _map(said);
    return Reaction(
      emoji: _need(map, 'emoji'),
      count: _need(map, 'count'),
      mine: _need(map, 'mine'),
      by: _all(map, 'by', _text),
    );
  }

  final String emoji;
  final int count;
  final bool mine;

  /// The first of them only.
  final List<String> by;
}

/// What following chat tells.
sealed class ChatEvent {}

/// From here on every change is told.
final class Ready extends ChatEvent {}

/// The conversation is so now. It may be told again unchanged.
final class Changed extends ChatEvent {
  Changed(this.conversation);
  final Conversation conversation;
}

/// The one here is not in it any more.
final class Left extends ChatEvent {
  Left(this.conversation);
  final String conversation;
}

final _random = Random.secure();

/// A name for something written, which nothing else will ever have. Sent
/// again under the same one, it is written once.
String newId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

class ChatClient {
  ChatClient(this._backend);

  final Backend _backend;

  Future<Map<Object?, Object?>> _call(
    String method,
    Map<String, Object?> args,
  ) async => _map(await _backend.call(chatContract, 'chat.$method', args));

  Future<Conversation> direct(String dot) async =>
      Conversation.read(await _call('direct', {'with': dot}));

  /// A new group of the one here and [members].
  Future<Conversation> group({
    required String id,
    required String name,
    required List<String> members,
  }) async => Conversation.read(
    await _call('group', {'id': id, 'name': name, 'members': members}),
  );

  Future<Conversation> add(
    String conversation, {
    required String id,
    required List<String> members,
  }) async => Conversation.read(
    await _call('add', {
      'conversation': conversation,
      'id': id,
      'members': members,
    }),
  );

  /// Takes [members] out; null if that was the one here, who left.
  Future<Conversation?> remove(
    String conversation, {
    required String id,
    required List<String> members,
  }) async {
    final said = await _call('remove', {
      'conversation': conversation,
      'id': id,
      'members': members,
    });
    return switch (said['conversation']) {
      null => null,
      final left => Conversation.read(left),
    };
  }

  /// The conversations of the one here, the last active first.
  Future<({List<Conversation> conversations, String? next})> list({
    String? after,
    int limit = 50,
  }) async {
    final said = await _call('list', {'after': ?after, 'limit': limit});
    return (
      conversations: _all(said, 'conversations', Conversation.read),
      next: _need<String?>(said, 'next'),
    );
  }

  Future<Conversation> get(String conversation) async =>
      Conversation.read(await _call('get', {'conversation': conversation}));

  /// The newest messages, or those before a place; the oldest first. Where
  /// there are none, there were none before it.
  Future<({List<Message> messages, String? before})> messages(
    String conversation, {
    String? before,
    int limit = 50,
  }) async {
    final said = await _call('messages', {
      'conversation': conversation,
      'before': ?before,
      'limit': limit,
    });
    return (
      messages: _all(said, 'messages', Message.read),
      before: _need<String?>(said, 'before'),
    );
  }

  /// The messages that are new, or read differently, since a place.
  Future<({List<Message> messages, String after, bool more})> changes(
    String conversation, {
    required String after,
    int limit = 100,
  }) async {
    final said = await _call('changes', {
      'conversation': conversation,
      'after': after,
      'limit': limit,
    });
    return (
      messages: _all(said, 'messages', Message.read),
      after: _need<String>(said, 'after'),
      more: _need<bool>(said, 'more'),
    );
  }

  Future<Message> say(
    String conversation, {
    required String id,
    required List<Block> blocks,
    String? replyTo,
  }) async => Message.read(
    await _call('say', {
      'conversation': conversation,
      'id': id,
      'blocks': [for (final b in blocks) b.written],
      'reply_to': ?replyTo,
    }),
  );

  Future<Message> edit(
    String conversation, {
    required String id,
    required String message,
    required List<Block> blocks,
  }) async => Message.read(
    await _call('edit', {
      'conversation': conversation,
      'id': id,
      'message': message,
      'blocks': [for (final b in blocks) b.written],
    }),
  );

  Future<Message> recall(
    String conversation, {
    required String id,
    required String message,
  }) async => Message.read(
    await _call('recall', {
      'conversation': conversation,
      'id': id,
      'message': message,
    }),
  );

  Future<Message> react(
    String conversation, {
    required String id,
    required String message,
    required String emoji,
    required bool on,
  }) async => Message.read(
    await _call('react', {
      'conversation': conversation,
      'id': id,
      'message': message,
      'emoji': emoji,
      'on': on,
    }),
  );

  /// The one here has read up to [message].
  Future<Conversation> read(String conversation, String message) async =>
      Conversation.read(
        await _call('read', {'conversation': conversation, 'message': message}),
      );

  /// What changes from now on, and nothing of what was. It ends only with an
  /// error that following again would not mend by itself.
  Stream<ChatEvent> follow() =>
      _backend.open(chatContract, 'chat.follow').expand((event) sync* {
        switch (event.kind) {
          case 'ready':
            yield Ready();
          case 'conversation':
            yield Changed(Conversation.read(_map(event.data)['conversation']));
          case 'left':
            yield Left(_need(_map(event.data), 'conversation'));
        }
      });
}

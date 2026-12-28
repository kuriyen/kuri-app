// One conversation at work: its messages, those before them as they are asked
// for, what changes, and what the person writes on its way out.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'blocks.dart';
import 'chats.dart';

/// Something written that the home has not said it has.
final class Unsent {
  Unsent(this.blocks, {this.replyTo}) : id = newId(), at = DateTime.now();

  /// The message's name from the start: however often it is sent, it is said
  /// once.
  final String id;
  final List<Block> blocks;
  final String? replyTo;
  final DateTime at;

  /// Why the home would not have it. It is not sent again by itself.
  BackendError? failed;
}

class Talk extends ChangeNotifier {
  Talk(this._chats, this._conversation);

  final Chats _chats;
  ChatClient get _client => _chats.client;

  Conversation get conversation => _conversation;
  Conversation _conversation;
  String get id => _conversation.id;

  /// The oldest first, from as far back as was asked for.
  List<Message> get messages => List.unmodifiable(_messages);
  final _messages = <Message>[];

  /// Whether they go back to the first there is.
  bool get fromStart => _fromStart;
  bool _fromStart = false;
  String? _before;

  bool get loaded => _loaded;
  bool _loaded = false;
  bool get loading => _loading;
  bool _loading = false;
  BackendError? get trouble => _trouble;
  BackendError? _trouble;

  /// The first message that was not read when the conversation was opened.
  String? get firstUnread => _firstUnread;
  String? _firstUnread;

  /// How many messages of others' are new to the person: those not read when
  /// the conversation was opened, and what was said since.
  int get fresh {
    if (_firstUnread == null) return 0;
    final since = _messages.reversed.takeWhile((m) => m.id != _lastThen);
    return _unreadThen + since.where((m) => !_chats.names.isMe(m.by)).length;
  }

  int _unreadThen = 0;
  String? _lastThen;

  /// Opened, and what is unread not found yet: the home counts messages that
  /// are still on their way here.
  bool _opening = false;

  /// Whether the one here is out of it.
  bool get gone => _gone;
  bool _gone = false;

  bool _stopped = false;
  bool get _over => _stopped || _gone;

  /// How often everything here was forgotten: an answer asked for before the
  /// last time is of no use.
  int _round = 0;

  final _timers = <Timer>{};

  Future<void> _wait(Duration time) {
    final done = Completer<void>();
    late final Timer timer;
    timer = Timer(time, () {
      _timers.remove(timer);
      done.complete();
    });
    _timers.add(timer);
    return done.future;
  }

  void _say() {
    if (!_stopped) notifyListeners();
  }

  /// Reads the newest messages, if none were read yet.
  Future<void> load() async {
    if (_loaded || _loading || _over) return;
    _loading = true;
    _trouble = null;
    _say();
    // From before the messages were read: what changes after it is asked for
    // again, and nothing is missed between the two.
    final place = _conversation.place;
    _opening = true;
    final round = _round;
    try {
      final page = await _client.messages(id);
      if (_over || round != _round) return;
      _messages
        ..clear()
        ..addAll(page.messages);
      _sentAlready();
      _before = page.before;
      _fromStart = page.before == null;
      _loaded = true;
      _known = place;
      _caught = place;
      _markUnread();
    } on BackendError catch (e) {
      _trouble = e;
    } finally {
      _loading = false;
      _say();
      if (round != _round) scheduleMicrotask(load);
    }
    if (_loaded) await _catchUp();
  }

  /// Once all that the home counts is here.
  void _markUnread() {
    if (!_opening || _conversation.place != _caught) return;
    _opening = false;
    final unread = _conversation.unread;
    _firstUnread = null;
    _unreadThen = unread;
    _lastThen = _messages.lastOrNull?.id;
    var left = unread;
    for (final m in _messages.reversed) {
      if (left == 0) break;
      if (_chats.names.isMe(m.by)) continue;
      _firstUnread = m.id;
      left--;
    }
  }

  /// The person comes to the conversation, or leaves it.
  void opened() {
    // Also where it was left and is come back to before anything was read.
    _opening = true;
    if (_loaded) {
      _markUnread();
      _say();
    } else {
      unawaited(load());
    }
  }

  void closed() {
    _opening = false;
    _firstUnread = null;
  }

  Future<BackendError?>? _readingOlder;
  bool get loadingOlder => _readingOlder != null;

  /// Reads the messages before those here.
  Future<void> older() => _older(50);

  /// Null once that is over, and why none came if they did not.
  Future<BackendError?> _older(int limit) {
    if (_readingOlder case final reading?) return reading;
    if (!_loaded || _fromStart || _over) return Future.value();
    final reading = _readingOlder = _readOlder(limit);
    _say();
    return reading;
  }

  Future<BackendError?> _readOlder(int limit) async {
    final round = _round;
    try {
      final page = await _client.messages(id, before: _before, limit: limit);
      if (_over || round != _round) return null;
      final came = {for (final m in page.messages) m.id};
      _messages
        ..removeWhere((m) => came.contains(m.id))
        ..insertAll(0, page.messages);
      // Asked for before nothing, a service gives the newest again. And one
      // that has none, or stays where it was, has no more to give.
      _fromStart =
          page.before == null ||
          page.before == _before ||
          page.messages.isEmpty;
      _before = page.before;
      return null;
    } on BackendError catch (e) {
      // Of before all was forgotten: it says nothing of how it is now.
      if (_over || round != _round) return null;
      // Asked for again when their end is next in sight.
      return e;
    } finally {
      _readingOlder = null;
      _say();
    }
  }

  /// Reads on and back till [message] is here, for as long as it is [wanted].
  /// False if it is not among them; throws where the home does not answer.
  Future<bool> reach(String message, {required bool Function() wanted}) async {
    var tries = 0;
    while (wanted() && !_over) {
      if (_messages.any((m) => m.id == message)) return true;
      // Nothing is here yet, or something newer is on its way.
      if (!_loaded || _conversation.place != _caught) {
        if (_trouble case final why? when !_loading && _catching != _round) {
          throw why;
        }
        if (_unheard case (final why, >= 3)) throw why;
        await _wait(const Duration(milliseconds: 200));
        continue;
      }
      if (_fromStart) break;
      final trouble = await _older(100);
      if (trouble == null) {
        tries = 0;
      } else if (mayPass(trouble) && tries < 3) {
        await _wait(trouble.retryAfter ?? waitOf(++tries));
      } else {
        throw trouble;
      }
    }
    return false;
  }

  /// How far the messages here are known, and the conversation's place that
  /// this is as new as.
  String? _known;
  String? _caught;
  int? _catching;

  /// Why what is newer was not told, and how often in a row it was asked for.
  (BackendError, int)? _unheard;

  /// How often anything was told of a message: an answer that was asked for
  /// before the last time may be older than what is here.
  int _changes = 0;

  /// The conversation is so now.
  void moved(Conversation now) {
    _conversation = now;
    _say();
    unawaited(_catchUp());
  }

  Future<void> _catchUp() async {
    final round = _round;
    if (_catching == round || !_loaded || _over) return;
    _catching = round;
    var tries = 0;
    try {
      while (!_over && round == _round && _conversation.place != _caught) {
        final place = _conversation.place;
        try {
          bool more;
          do {
            final news = await _client.changes(id, after: _known!);
            if (_over || round != _round) return;
            _changes++;
            _unheard = null;
            news.messages.forEach(_put);
            _known = news.after;
            more = news.more;
            _say();
          } while (more);
          _caught = place;
          tries = 0;
          if (_opening) {
            _markUnread();
            _say();
          }
        } on BackendError catch (e) {
          if (_over || round != _round) return;
          if (e.code == 'resume_expired') return forget();
          if (!mayPass(e)) {
            _trouble = e;
            return _say();
          }
          _unheard = (e, ++tries);
          await _wait(e.retryAfter ?? waitOf(tries));
        }
      }
    } finally {
      if (_catching == round) _catching = null;
    }
  }

  /// Takes [m] for how the message reads now.
  void _put(Message m) {
    _unsent.removeWhere((u) => u.id == m.id);
    final at = _messages.lastIndexWhere((x) => x.id == m.id);
    if (at >= 0) {
      _messages[at] = m;
      return;
    }
    // Older than those here: it comes when they are asked for.
    if (!_fromStart &&
        _messages.isNotEmpty &&
        m.at.isBefore(_messages.first.at)) {
      return;
    }
    var to = _messages.length;
    while (to > 0 && _messages[to - 1].at.isAfter(m.at)) {
      to--;
    }
    _messages.insert(to, m);
  }

  void _sentAlready() {
    final here = {for (final m in _messages) m.id};
    _unsent.removeWhere((u) => here.contains(u.id));
  }

  /// Reads everything again: what is here may never have been.
  void forget() {
    _round++;
    _messages.clear();
    _loaded = false;
    _fromStart = false;
    _before = _known = _caught = null;
    _unheard = null;
    _say();
    scheduleMicrotask(load);
  }

  // What is written here.

  List<Unsent> get unsent => List.unmodifiable(_unsent);
  final _unsent = <Unsent>[];
  bool _sending = false;

  void say(List<Block> blocks, {String? replyTo}) {
    _unsent.add(Unsent(blocks, replyTo: replyTo));
    _firstUnread = null;
    _say();
    unawaited(_send());
  }

  /// Sends what is written, one after another, so that it is said in order;
  /// what no answer came for again, until one does.
  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    var tries = 0;
    try {
      while (!_over) {
        final next = _unsent.where((u) => u.failed == null).firstOrNull;
        if (next == null) return;
        try {
          final said = await _client.say(
            id,
            id: next.id,
            blocks: next.blocks,
            replyTo: next.replyTo,
          );
          tries = 0;
          _unsent.remove(next);
          // It may have been told of already, and reacted to since.
          if (!_messages.any((m) => m.id == said.id)) _put(said);
        } on BackendError catch (e) {
          // Told of meanwhile: it was only the answer that got lost.
          if (!_unsent.contains(next)) continue;
          if (mayPass(e)) {
            await _wait(e.retryAfter ?? waitOf(++tries));
            continue;
          }
          next.failed = e;
        }
        _say();
      }
    } finally {
      _sending = false;
    }
  }

  void sendAgain(Unsent unsent) {
    unsent.failed = null;
    _say();
    unawaited(_send());
  }

  void discard(Unsent unsent) {
    _unsent.remove(unsent);
    _say();
  }

  /// Asks for a change to a message; its answer is how the message reads.
  Future<void> _change(Future<Message> Function() ask) async {
    final (before, round) = (_changes, _round);
    final m = await ask();
    if (_over || before != _changes || round != _round) return;
    _put(m);
    _say();
  }

  Future<void> edit(Message m, List<Block> blocks) => _change(
    () => _client.edit(id, id: newId(), message: m.id, blocks: blocks),
  );

  Future<void> recall(Message m) =>
      _change(() => _client.recall(id, id: newId(), message: m.id));

  Future<void> react(Message m, String emoji, {required bool on}) => _change(
    () => _client.react(id, id: newId(), message: m.id, emoji: emoji, on: on),
  );

  Future<void> add(List<String> members) =>
      _chats.asked(() => _client.add(id, id: newId(), members: members));

  /// Takes [members] out, the one here perhaps.
  Future<void> remove(List<String> members) async {
    final now = await _client.remove(id, id: newId(), members: members);
    now == null ? _chats.drop(id) : await _chats.asked(() async => now);
  }

  String? _read;

  /// The person has the last message before their eyes.
  Future<void> look() async {
    final last = _messages.lastOrNull;
    if (last == null || _over || _opening || _conversation.unread == 0) return;
    if (_read == last.id) return;
    _read = last.id;
    try {
      await _chats.asked(() => _client.read(id, last.id));
    } on BackendError {
      // Said again when they next look.
      if (_read == last.id) _read = null;
    }
  }

  void left() {
    _gone = true;
    _quiet();
    _say();
  }

  void _quiet() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  void stop() {
    _stopped = true;
    _quiet();
    dispose();
  }
}

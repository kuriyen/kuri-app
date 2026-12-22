import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'conversation.dart';
import 'source.dart';

/// What came of something the person did, where the conversation cannot say
/// it.
enum Remark {
  /// Their words are over [Talk.maxText], and were not sent.
  tooLong,

  /// The question they answered was over already, and the answer changed
  /// nothing.
  over,
}

/// Keeps up with the conversation, and hands over what the person says.
class Talk extends ChangeNotifier {
  /// Begins to follow [_source], until [dispose].
  Talk(this._source) {
    unawaited(_keepUp());
  }

  /// The most one message holds, in bytes of UTF-8.
  static const maxText = 32 * 1024;

  /// A stream says something at least every 15 seconds. One that was quiet
  /// for this long is broken.
  static const _quiet = Duration(seconds: 40);

  /// How long a call may take. After it, whether it arrived is not known.
  static const _patience = Duration(seconds: 30);

  final TinkerSource _source;

  /// The conversation as far as it is known.
  final conversation = Conversation();

  /// What came of the last thing the person did.
  Remark? get remark => _remark;
  Remark? _remark;

  StreamIterator<Map<String, Object?>>? _items;
  Completer<void>? _pause;
  bool _now = false;
  bool _disposed = false;
  Future<void> _said = Future.value();

  @override
  void dispose() {
    _disposed = true;
    again();
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Opens the stream again, now: something says that this one is behind, or
  /// broken without having noticed.
  void again() {
    _now = true;
    _items?.cancel().ignore();
    if (_pause case final pause? when !pause.isCompleted) pause.complete();
  }

  Future<void> _keepUp() async {
    var failures = 0;
    while (!_disposed) {
      _now = false;
      // A stream goes on for a minute. One that ends at once would be opened
      // over and over.
      final short = Timer(const Duration(seconds: 5), () {});
      try {
        await _follow();
      } on TinkerFault catch (fault) {
        conversation.link = fault == TinkerFault.unreachable
            ? const Broken()
            : Down(fault);
      } on Object {
        conversation.link = const Broken();
      }
      failures = short.isActive ? failures + 1 : 0;
      short.cancel();
      _changed();
      if (failures > 0 && !_now) {
        final pause = _pause = Completer<void>();
        final timer = Timer(
          Duration(seconds: min(15, 1 << min(failures - 1, 4))),
          pause.complete,
        );
        await pause.future;
        timer.cancel();
      }
    }
  }

  /// Reads one stream to its end.
  Future<void> _follow() async {
    final (:log, :since) = conversation.place;
    final items = _items = StreamIterator(
      _source.follow(log: log, since: since).timeout(_quiet),
    );
    var welcomed = false;
    try {
      while (await items.moveNext()) {
        switch (items.current) {
          case {'welcome': final Map<Object?, Object?> welcome}:
            conversation.welcome(welcome);
            welcomed = true;
          case {'event': final Map<Object?, Object?> event} when welcomed:
            conversation.happened(event);
          // `still`, or what only a newer program says.
          default:
            continue;
        }
        _changed();
      }
    } finally {
      items.cancel().ignore();
    }
    if (!welcomed && !_now) throw const FormatException('no welcome');
  }

  /// Says [text], after what was said before it. Whether it went on its way:
  /// one that says nothing, or too much, does not.
  bool say(String text) {
    _remark = null;
    final sent = text.trim().isNotEmpty;
    if (sent && utf8.encode(text).length > maxText) {
      _remark = Remark.tooLong;
      _changed();
      return false;
    }
    if (sent) {
      final words = conversation.saying(text);
      _said = _said.then((_) => _say(words));
    }
    _changed();
    return sent;
  }

  Future<void> _say(Outgoing words) async {
    try {
      final message = await _source.say(words.text).timeout(_patience);
      conversation.taken(words, message);
    } on Object catch (error) {
      // `storage`: the assistant's program did not answer as it should, and
      // may have them.
      final refused = error is TinkerFault && error.name != 'storage';
      conversation.lost(words, refused ? error : null);
      if (!refused) again();
    }
    _changed();
  }

  /// Says [words] again, which did not arrive or perhaps did not.
  void sayAgain(Outgoing words) {
    conversation.dismiss(words);
    say(words.text);
  }

  /// Takes back [words] that did not arrive, or perhaps did not.
  String takeBack(Outgoing words) {
    conversation.dismiss(words);
    _changed();
    return words.text;
  }

  /// Answers [asked]: whether the assistant may do it.
  Future<void> answer(Asked asked, {required bool allow}) async {
    if (asked.settled != null || asked.sent != null) return;
    _remark = null;
    asked
      ..sent = allow
      ..failed = false;
    _changed();
    try {
      final (:log, :name) = asked.id;
      await _source
          .answer(log: log, question: name, allow: allow)
          .timeout(_patience);
    } on Object catch (error) {
      asked.sent = null;
      if (_isOver(error)) {
        conversation.settle(asked.id, Settled.gone);
        _remark = Remark.over;
        again();
      } else {
        asked.failed = true;
      }
    }
    _changed();
  }

  /// Ends the turn that runs.
  Future<void> stop() async {
    final turn = conversation.running;
    if (turn == null || conversation.stopping) return;
    _remark = null;
    conversation
      ..stopping = true
      ..stopFailed = false;
    _changed();
    try {
      await _source.stop(log: turn.log, turn: turn.name).timeout(_patience);
    } on Object catch (error) {
      if (_isOver(error)) again();
      if (conversation.running == turn) {
        conversation
          ..stopping = false
          ..stopFailed = !_isOver(error);
      }
    }
    _changed();
  }

  /// The question or the turn is over, or of a log that is.
  static bool _isOver(Object error) =>
      error is TinkerFault && error.name == 'not_found';
}

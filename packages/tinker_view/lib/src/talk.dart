import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'conversation.dart';
import 'linking.dart';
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

  /// How often a question that waits in another app is asked after.
  static const _askAfter = Duration(seconds: 2);

  final TinkerSource _source;

  /// The conversation as far as it is known.
  final conversation = Conversation();

  /// Whether the person's Tinker can be asked for, while they have none.
  Linking get linking => _linking;
  Linking _linking = const Unknown();

  /// Whether the bridge is being told to ask, or to take that back.
  bool get linkingSent => _linkingSent;
  bool _linkingSent = false;
  Timer? _askingAfter;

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
    _askingAfter?.cancel();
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
        fault == TinkerFault.unreachable
            ? conversation.link = const Broken()
            : conversation.refused(fault);
      } on Object {
        conversation.link = const Broken();
      }
      failures = short.isActive ? failures + 1 : 0;
      short.cancel();
      _changed();
      // Asked for again with each stream that is refused: a page that comes
      // back finds the question where it stands.
      if (conversation.notLinked && !_linkingSent) unawaited(_lookAtLinking());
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
            if (!conversation.notLinked) _stands(const Unknown());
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

  void _stands(Linking linking) {
    _linking = linking;
    _askingAfter?.cancel();
    if (linking is Waits && !_disposed) {
      _askingAfter = Timer(_askAfter, () => unawaited(_lookAtLinking()));
    }
  }

  /// Learns how the question for the person's Tinker stands.
  Future<void> _lookAtLinking() async {
    final before = _linking;
    try {
      final stands = Linking.of(await _source.linking().timeout(_patience));
      // Something the person did, or a conversation, came first.
      if (_disposed || _linkingSent || !identical(before, _linking)) return;
      if (stands is! Agreed) {
        // How an earlier question ended is not why the last was not put.
        if (stands is Offered && before is Offered && before.fault != null) {
          return;
        }
        _stands(stands);
      } else if (before is Waits) {
        _stands(stands);
        again();
      } else {
        // They agreed once, and it was taken back since.
        _stands(const Offered());
      }
    } on TinkerFault catch (fault) {
      if (_disposed || _linkingSent || !identical(before, _linking)) return;
      _stands(switch (fault.name) {
        'no_such_method' || 'read_only' || 'no_person' => const NotOffered(),
        _ => before,
      });
    } on Object {
      // The link broke. What was known stands until it is asked again.
      if (!_disposed && !_linkingSent) _stands(_linking);
    }
    _changed();
  }

  /// Asks for the person's Tinker. They answer in another app.
  Future<void> link() => _tellLinking(_source.link);

  /// Takes that question back.
  Future<void> stopLinking() => _tellLinking(_source.stopLinking);

  Future<void> _tellLinking(
    Future<Map<Object?, Object?>> Function() tell,
  ) async {
    if (_linkingSent) return;
    final before = _linking;
    _linkingSent = true;
    _changed();
    Linking stands;
    try {
      stands = Linking.of(await tell().timeout(_patience));
    } on TinkerFault catch (fault) {
      stands = before is Waits ? before : Offered(fault: fault);
    } on Object {
      stands = before is Waits
          ? before
          : const Offered(fault: TinkerFault.unreachable);
    }
    _linkingSent = false;
    if (_disposed) return;
    _stands(stands);
    if (stands is Agreed) again();
    _changed();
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
      // Before there is a conversation there is nobody to say it to.
      final log = words.log ?? (throw TinkerFault.unreachable);
      final message = await _source
          .say(words.text, log: log)
          .timeout(_patience);
      conversation.taken(words, message);
    } on Object catch (error) {
      // `storage`: the assistant's program did not answer as it should, and
      // may have them.
      final refused = error is TinkerFault && error.name != 'storage';
      conversation.lost(words, refused ? error : null);
      // Not the conversation they were written in, or perhaps taken.
      if (!refused || _isOver(error)) again();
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

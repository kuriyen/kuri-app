import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_view/src/source.dart';

/// A follow that was opened, to say things on.
class Followed {
  Followed(this.log, this.since);

  final String? log;
  final int? since;
  late final items = StreamController<Map<String, Object?>>(
    onCancel: () => left = true,
  );

  /// Whether the view closed it.
  bool left = false;

  void welcome(String log, {int last = 0, int missed = 0, String? account}) =>
      items.add({
        'welcome': {
          'log': log,
          'last': last,
          'missed': missed,
          'account': ?account,
        },
      });

  void still() => items.add({'still': true});

  /// Says [fields] as the event [n].
  void event(int n, String kind, [Map<String, Object?> fields = const {}]) =>
      items.add({
        'event': {'n': n, 'at': 1766400000000 + n, 'kind': kind, ...fields},
      });
}

/// The other side of the conversation, which does as the test says.
class FakeSource implements TinkerSource {
  final follows = <Followed>[];

  /// What was asked for, as `say WORDS`, `answer LOG QUESTION ALLOW` and
  /// `stop LOG TURN`.
  final calls = <String>[];

  /// Answers the next follow with this instead of a stream.
  Object? refuseFollow;

  /// What `linking` answers, a map or an error. It is not among [calls].
  Object linkingSays = TinkerFault.unknownHere;

  /// How often that was asked.
  int looks = 0;

  /// Each call's reply, in turn; without one, a call waits.
  final replies = <Object>[];
  final _waiting = <Completer<Object>>[];

  Followed get now => follows.last;

  /// Replies to the oldest call that waits.
  void reply(Object with_) => _waiting.removeAt(0).complete(with_);

  @override
  Stream<Map<String, Object?>> follow({String? log, int? since}) {
    final followed = Followed(log, since);
    follows.add(followed);
    if (refuseFollow case final error?) return Stream.error(error);
    return followed.items.stream;
  }

  Future<Object> _call(String what) async {
    calls.add(what);
    final Object reply;
    if (replies.isEmpty) {
      final waits = Completer<Object>();
      _waiting.add(waits);
      reply = await waits.future;
    } else {
      reply = replies.removeAt(0);
    }
    if (reply is Exception) throw reply;
    return reply;
  }

  @override
  Future<String> say(String text, {required String log}) async {
    logs.add(log);
    return '${await _call('say $text')}';
  }

  /// Which conversation each `say` was for.
  final logs = <String>[];

  @override
  Future<void> answer({
    required String log,
    required String question,
    required bool allow,
  }) => _call('answer $log $question $allow');

  @override
  Future<void> stop({required String log, required String turn}) =>
      _call('stop $log $turn');

  @override
  Future<Map<Object?, Object?>> link() async => await _call('link') as Map;

  @override
  Future<Map<Object?, Object?>> linking() async {
    looks++;
    if (linkingSays case final Exception error) throw error;
    return linkingSays as Map;
  }

  @override
  Future<Map<Object?, Object?>> stopLinking() async =>
      await _call('stop linking') as Map;
}

/// Moves the clock on by [time], and lets everything come of it. The end of a
/// stream is told outside the test's own clock.
Future<void> settle(
  WidgetTester tester, [
  Duration time = Duration.zero,
]) async {
  await tester.pump(time);
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
}

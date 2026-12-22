// The bridge's client against what the contract's crate encoded: it asks
// what the bridge reads, tells refusals by their names, and says when there
// may be something new to look at.

import 'dart:async';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:kuri_pub_setup/tinker.dart';
import 'package:tinker_view/tinker_view.dart';

const log = '18a3f0c2d9e4';

HomeTinker over(FakeClient client, {void Function()? onEnded}) =>
    HomeTinker(() async => client, onEnded: onEnded);

LinkError refusal(String message) =>
    LinkError(fault: FaultCode.app, message: message);

/// A stream that gives what it is fed, and nothing until then.
class _Slow implements LinkStream {
  final _parts = StreamController<Uint8List>();
  late final _reads = StreamIterator(_parts.stream);
  int disposed = 0;

  void feed(List<int> bytes) => _parts.add(Uint8List.fromList(bytes));

  @override
  Future<Uint8List> read({required int max}) async =>
      await _reads.moveNext() ? _reads.current : Uint8List(0);

  @override
  void dispose() => disposed++;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  Object? asked(String name) => cbor.decode(golden(name)).toObject();

  test('it asks as the bridge reads', () async {
    final done = Uint8List.fromList([0xa0]);
    final client = FakeClient(
      {'say': golden('said_queued'), 'answer': done, 'stop': done},
      streams: {'follow': FakeStream(Uint8List(0))},
    );
    final tinker = over(client);
    await tinker.follow(log: log, since: 42).drain<void>();
    final words = 'Make the buttons bigger\nand the text too';
    expect(await tinker.say(words, log: log), 'm4');
    await tinker.answer(log: log, question: 'q3', allow: false);
    await tinker.stop(log: log, turn: 't1');
    expect(client.asked.map((a) => a.method), [
      'follow',
      'say',
      'answer',
      'stop',
    ]);
    expect(client.asked.map((a) => a.args), [
      asked('ask_follow'),
      asked('ask_say'),
      asked('ask_answer'),
      asked('ask_stop'),
    ]);
  });

  test('a link is asked for, looked at and taken back', () async {
    Uint8List says(Map<String, Object> state) =>
        Uint8List.fromList(cbor.encode(CborValue(state)));
    final waits = {'state': 'asked', 'until': 1797840300000, 'in': 'home'};
    final client = FakeClient({
      'link': says(waits),
      'linking': says({'state': 'linked', 'account': 'ana'}),
      'stop_linking': says({'state': 'none'}),
    });
    final tinker = over(client);
    expect(await tinker.link(), waits);
    expect(await tinker.linking(), {'state': 'linked', 'account': 'ana'});
    expect(await tinker.stopLinking(), {'state': 'none'});
    expect(client.asked.map((a) => (a.method, '${a.args}')), [
      ('link', '{}'),
      ('linking', '{}'),
      ('stop_linking', '{}'),
    ]);
  });

  test('a bridge that links nobody is told from one out of reach', () async {
    const older = LinkError(
      fault: FaultCode.methodNotFound,
      message: 'linking',
    );
    await expectLater(
      over(FakeClient({'linking': older})).linking(),
      throwsA(equals(TinkerFault.unknownHere)),
    );
  });

  test('a first look asks for everything, naming nothing', () async {
    final client = FakeClient(
      {},
      streams: {'follow': FakeStream(Uint8List(0))},
    );
    await over(client).follow().drain<void>();
    expect(client.asked.single.args, isEmpty);
  });

  test('each item is handed on, the ones unknown here too', () async {
    final stream = FakeStream(golden('follow'), chunk: 5);
    final items = await over(
      FakeClient({}, streams: {'follow': stream}),
    ).follow().toList();
    expect(items, hasLength(8));
    expect(items[5], {'newer': true});
    expect(stream.disposed, 1);
  });

  group('an end is told', () {
    Future<int> ends({int? since}) async {
      var times = 0;
      await over(
        FakeClient({}, streams: {'follow': FakeStream(golden('follow'))}),
        onEnded: () => times++,
      ).follow(log: since == null ? null : log, since: since).drain<void>();
      return times;
    }

    test('when it happens', () async => expect(await ends(), 1));
    test('when it happened while the page was away', () async {
      expect(await ends(since: 2), 1);
    });
    test('and not when it is only told again', () async {
      expect(await ends(since: 5), 0);
    });
  });

  test('a stream that breaks, or stops within an item, is an error', () async {
    final broken = FakeStream(golden('follow'), chunk: 5, breaksAfter: 40);
    await expectLater(
      over(FakeClient({}, streams: {'follow': broken})).follow().toList(),
      throwsA(isA<LinkError>()),
    );
    expect(broken.disposed, 1);
    final bytes = golden('follow');
    final cut = FakeStream(bytes.sublist(0, bytes.length - 3));
    await expectLater(
      over(FakeClient({}, streams: {'follow': cut})).follow().toList(),
      throwsFormatException,
    );
    expect(cut.disposed, 1);
  });

  test('one that is no longer read is closed at once', () async {
    final stream = _Slow();
    final items = StreamIterator(
      over(FakeClient({}, streams: {'follow': stream})).follow(),
    );
    stream.feed(golden('follow'));
    expect(await items.moveNext(), isTrue);
    // The next read waits, for a minute perhaps.
    await items.cancel();
    expect(stream.disposed, 1);
  });

  test('one that opens only after it was given up on is closed too', () async {
    final stream = FakeStream(golden('follow'));
    final gate = Completer<void>();
    final client = FakeClient({}, streams: {'follow': stream})
      ..gate = gate.future;
    final reading = over(client).follow().listen((_) => fail('it was read'));
    await Future<void>.delayed(Duration.zero);
    await reading.cancel();
    gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(stream.disposed, 1);
  });

  group('a refusal is told by its name', () {
    Future<void> refused(Object by, Matcher as) async {
      final tinker = over(
        FakeClient({'say': by, 'answer': by}, streams: {'follow': by}),
      );
      await expectLater(tinker.say('x', log: 'a'), throwsA(as));
      await expectLater(tinker.follow().toList(), throwsA(as));
      await expectLater(
        tinker.answer(log: log, question: 'q', allow: true),
        throwsA(as),
      );
    }

    test('the bridge\'s', () async {
      await refused(
        refusal('no_conversation: it does not run'),
        equals(const TinkerFault('no_conversation', 'it does not run')),
      );
    });
    test('the gateway\'s, of a pairing without it', () async {
      await refused(
        const LinkError(fault: FaultCode.denied, message: 'not granted'),
        equals(const TinkerFault('read_only', 'not granted')),
      );
    });
    test('and a bridge that is not there', () async {
      await refused(
        const LinkError(fault: FaultCode.unavailable, message: 'no back end'),
        equals(TinkerFault.unreachable),
      );
    });
    test('while a link that broke is no refusal', () async {
      await refused(const LinkError(message: 'lost'), isA<LinkError>());
    });
  });

  test('a bridge out of reach heard nothing, and is tried again', () async {
    var tries = 0;
    final tinker = HomeTinker(() async {
      if (++tries == 1) throw const LinkError(message: 'no way through');
      return FakeClient({'say': golden('said_started')});
    });
    await expectLater(
      tinker.say('x', log: 'a'),
      throwsA(equals(TinkerFault.unreachable)),
    );
    expect(await tinker.say('x', log: 'a'), 'm1');
    expect(await tinker.say('x', log: 'a'), 'm1');
    expect(tries, 2, reason: 'once reached, it stays so');
  });
}

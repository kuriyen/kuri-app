import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/backend.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart' hide Backend;
import 'package:kuri_shell/kuri_shell.dart';

Uint8List _cbor(Object? v) => Uint8List.fromList(cbor.encode(CborValue(v)));

Uint8List _frames(List<Object?> items) {
  final out = BytesBuilder();
  for (final item in items) {
    final body = _cbor(item);
    out.add((ByteData(4)..setUint32(0, body.length)).buffer.asUint8List());
    out.add(body);
  }
  return out.takeBytes();
}

Map<String, Object?> _ready(String cursor) => {
  'event': 'ready',
  'cursor': cursor,
};

Map<String, Object?> _said(String id, String cursor) => {
  'event': 'conversation',
  'conversation': {'id': id},
  'cursor': cursor,
};

const _beat = {'event': 'heartbeat'};

TypeMatcher<BackendError> _refused(String code, {bool offline = false}) =>
    isA<BackendError>()
        .having((e) => e.code, 'code', code)
        .having((e) => e.offline, 'offline', offline);

/// Gives each stream asked for in turn, or throws it; and the last again
/// when they are used up.
class _Streams extends FakeClient {
  _Streams(this.turns) : super(const {});
  final List<Object> turns;

  List<Object?> get froms => [for (final a in asked) (a.args! as Map)['after']];

  @override
  Future<LinkStream> open({
    required String method,
    required List<int> argsCbor,
  }) async {
    asked.add(Asked(method, cbor.decode(argsCbor).toObject()));
    final turn = turns[asked.length.clamp(1, turns.length) - 1];
    if (turn is LinkStream) return turn;
    throw turn;
  }
}

/// What an app hears while [seconds] go by.
({List<Event> events, List<Object> errors, bool done}) _hear(
  LinkClient client, {
  int seconds = 1,
  String? from,
}) {
  final events = <Event>[];
  final errors = <Object>[];
  var done = false;
  fakeAsync((time) {
    final heard = LinkBackend((_) async => client)
        .open('chat/1', 'chat.follow', from: from)
        .listen(events.add, onError: errors.add, onDone: () => done = true);
    time.elapse(Duration(seconds: seconds));
    heard.cancel();
    time.flushMicrotasks();
  });
  return (events: events, errors: errors, done: done);
}

/// A service that reads no more: a write after [reads] of them fails.
class _Deaf extends FakeStream {
  _Deaf(
    super.incoming, {
    this.reads = 0,
    this.after = Duration.zero,
    super.holds,
  });
  final int reads;

  /// How long it takes to answer.
  final Duration after;

  @override
  Future<Uint8List> read({required int max}) async {
    await Future<void>.delayed(after);
    return super.read(max: max);
  }

  @override
  Future<void> write({required List<int> data}) async {
    if (written.length >= reads) {
      throw const LinkError(message: 'the stream was stopped');
    }
    return super.write(data: data);
  }
}

void main() {
  group('a call', () {
    test('goes to the service its contract names, once reached', () async {
      final reached = <String>[];
      final client = FakeClient({
        'chat.get': _cbor({'id': 'direct_1'}),
      });
      final backend = LinkBackend((service) async {
        reached.add(service);
        return client;
      });
      final args = {'conversation': 'direct_1'};
      expect(await backend.call('chat/1', 'chat.get', args), {
        'id': 'direct_1',
      });
      await backend.call('chat/1', 'chat.get', args);
      expect(reached, ['chat']);
      expect(client.asked.first.args, args);
    });

    test('answers with values as the contract of a backend says', () async {
      final client = FakeClient({
        'time': _cbor({
          'at': BigInt.from(1766400000000),
          'list': [1, 'a', null, true, 0.5],
        }),
        'large': _cbor({'n': BigInt.from(maxSafeInteger) + BigInt.one}),
        'bytes': _cbor({'b': Uint8List(3)}),
        'keys': _cbor({1: 'a'}),
        'cut': Uint8List.fromList([0xa1]),
      });
      final backend = LinkBackend((_) async => client);
      expect(await backend.call('x/1', 'time'), {
        'at': 1766400000000,
        'list': [1, 'a', null, true, 0.5],
      });
      for (final bad in ['large', 'bytes', 'keys', 'cut']) {
        await expectLater(
          backend.call('x/1', bad),
          throwsA(_refused('bad_answer')),
          reason: bad,
        );
      }
    });

    test('that is refused says so in one shape', () async {
      const by = {
        FaultCode.denied: ('denied', false),
        FaultCode.methodNotFound: ('no_such_method', false),
        FaultCode.badRequest: ('bad_request', false),
        FaultCode.unsupportedVersion: ('unsupported_version', false),
        FaultCode.unavailable: ('unavailable', true),
        FaultCode.notServed: ('unavailable', true),
        FaultCode.unknown: ('unknown', false),
        null: ('unreachable', true),
      };
      expect(
        by.keys.toSet(),
        {...FaultCode.values, null}..remove(FaultCode.app),
      );
      for (final MapEntry(key: fault, value: (code, offline)) in by.entries) {
        final backend = LinkBackend(
          (_) async => FakeClient({'m': LinkError(fault: fault, message: '')}),
        );
        await expectLater(
          backend.call('x/1', 'm'),
          throwsA(_refused(code, offline: offline)),
        );
      }
      final own = LinkBackend(
        (_) async => FakeClient({
          'm': const LinkError(
            fault: FaultCode.app,
            message: 'not_found: no such conversation',
          ),
        }),
      );
      await expectLater(
        own.call('x/1', 'm'),
        throwsA(
          _refused(
            'not_found',
          ).having((e) => e.message, 'message', 'no such conversation'),
        ),
      );
    });

    test('that the home answered, if only to say it cannot, is known', () {
      const none = LinkError(fault: FaultCode.notServed, message: 'x');
      expect(homeAnswered(none), isTrue);
      expect(homeAnswered(const LinkError(streamCode: 2, message: '')), isTrue);
      expect(homeAnswered(const LinkError(message: 'no route')), isFalse);
      expect(homeAnswered(StateError('no relay')), isFalse);
    });

    test('to a home out of reach is offline', () async {
      final backend = LinkBackend((_) async => throw StateError('no relay'));
      await expectLater(
        backend.call('x/1', 'm'),
        throwsA(_refused('unreachable', offline: true)),
      );
    });
  });

  group('a stream', () {
    for (final chunk in [1, 3, 1 << 20]) {
      test('is cut into its events, $chunk bytes at a time', () {
        final heard = _hear(
          _Streams([
            FakeStream(
              _frames([_ready('0'), _said('a', '1'), _beat, _said('b', '2')]),
              chunk: chunk,
              holds: true,
            ),
          ]),
        );
        expect(heard.events.map((e) => (e.kind, e.resume)), [
          ('ready', '0'),
          ('conversation', '1'),
          ('heartbeat', '1'),
          ('conversation', '2'),
        ]);
        expect(heard.events[1].data, {
          'conversation': {'id': 'a'},
        });
        expect(heard.errors, isEmpty);
      });
    }

    // The home's own samples: `samples/chat/follow.stream.bin` of kuri-dot, and
    // `later.follow.event.cbor`.
    test('of the home\'s chat is read as it wrote it', () {
      Uint8List sample(String name) =>
          File('test/golden/chat_follow_$name').readAsBytesSync();
      final heard = _hear(
        _Streams([FakeStream(sample('stream.bin'), chunk: 7)]),
      );
      const direct = 'direct_968528717898afac82bb753db3eacad6';
      const group = 'group_4717499af696539679e9703a9b5f86ba';
      expect(heard.events.map((e) => (e.kind, e.resume)), [
        ('ready', '15'),
        ('conversation', '16.$direct'),
        ('heartbeat', '16.$direct'),
        ('left', '17.$group'),
      ]);
      expect(heard.events.last.data, {'conversation': group});
      expect(heard.errors.single, _refused('not_member'));
      expect(heard.done, isTrue);

      // One that this app does not know yet moves it on all the same.
      final later = _hear(
        _Streams([
          FakeStream(
            _frames([
              _ready('8'),
              cbor.decode(sample('later.cbor')).toObject(),
            ]),
            holds: true,
          ),
        ]),
      );
      expect(later.events.map((e) => (e.kind, e.resume)), [
        ('ready', '8'),
        ('later', '9'),
      ]);
    });

    test('that ends is opened again where it was, and the app sees none of '
        'it', () {
      final first = FakeStream(_frames([_ready('0'), _said('a', '1')]));
      final client = _Streams([
        first,
        FakeStream(_frames([_ready('1'), _said('b', '2')]), holds: true),
      ]);
      final heard = _hear(client, seconds: 2);
      expect(client.froms, [null, '1']);
      expect(heard.events.map((e) => e.resume), ['0', '1', '2']);
      expect(heard.events.where((e) => e.isReady), hasLength(1));
      expect(heard.done, isFalse);
      expect(first.disposed, 1);
    });

    test('goes on from where the app says', () {
      final client = _Streams([
        FakeStream(_frames([_ready('7')]), holds: true),
      ]);
      expect(_hear(client, from: '7').events.single.isReady, isTrue);
      expect(client.froms, ['7']);
    });

    test('cut within an event is opened again from the one before', () {
      final whole = _frames([_ready('0'), _said('a', '1')]);
      final client = _Streams([
        FakeStream(whole.sublist(0, whole.length - 2)),
        FakeStream(_frames([_ready('0'), _said('a', '1')]), holds: true),
      ]);
      final heard = _hear(client, seconds: 2);
      expect(client.froms, [null, '0']);
      expect(heard.events.map((e) => e.resume), ['0', '1']);
    });

    test('that breaks at once is not asked for without a pause', () {
      final client = _Streams([const LinkError(message: 'no way through')]);
      final heard = _hear(client, seconds: 100);
      // At 0, 1, 3, 7, 15, 31, 61 and 91 seconds.
      expect(client.asked, hasLength(8));
      expect(heard.errors, isEmpty);
      expect(heard.done, isFalse);
    });

    test('that says nothing for long is taken for cut', () {
      final silent = FakeStream(_frames([_ready('0')]), holds: true);
      final client = _Streams([
        silent,
        FakeStream(_frames([_ready('0'), _said('a', '1')]), holds: true),
      ]);
      expect(_hear(client, seconds: 45).events, hasLength(1));
      expect(client.asked, hasLength(1));

      final again = _Streams([
        FakeStream(_frames([_ready('0')]), holds: true),
        FakeStream(_frames([_ready('0'), _said('a', '1')]), holds: true),
      ]);
      expect(_hear(again, seconds: 55).events, hasLength(2));
      expect(again.froms, [null, '0']);
    });

    test('ends with an error that opening it again would not mend', () {
      for (final (turn, code) in [
        (
          const LinkError(fault: FaultCode.denied, message: 'pair first'),
          'denied',
        ),
        (
          const LinkError(
            fault: FaultCode.app,
            message: 'resume_expired: from later than the logs',
          ),
          'resume_expired',
        ),
        (
          FakeStream(
            _frames([
              _ready('0'),
              {'event': 'end', 'fault': 'too_many_streams: a newer one'},
            ]),
          ),
          'too_many_streams',
        ),
        (FakeStream(_frames([_beat])), 'bad_answer'),
        (FakeStream(_frames(['text'])), 'bad_answer'),
        (FakeStream(Uint8List.fromList([255, 0, 0, 0])), 'bad_answer'),
      ]) {
        final client = _Streams([turn]);
        final heard = _hear(client, seconds: 60);
        expect(heard.errors, [_refused(code)], reason: code);
        expect(heard.done, isTrue);
        expect(client.asked, hasLength(1));
      }
    });

    test('goes on after a failure that may pass', () {
      final client = _Streams([
        FakeStream(
          _frames([
            _ready('0'),
            {'event': 'end', 'fault': 'storage: disk full'},
          ]),
        ),
        const LinkError(fault: FaultCode.unavailable, message: ''),
        FakeStream(_frames([_ready('0'), _said('a', '1')]), holds: true),
      ]);
      final heard = _hear(client, seconds: 5);
      expect(heard.errors, isEmpty);
      expect(heard.events.map((e) => e.resume), ['0', '1']);
    });

    test('that nobody listens to any more is freed, and not opened again', () {
      fakeAsync((time) {
        final stream = FakeStream(_frames([_ready('0')]), holds: true);
        final client = _Streams([stream]);
        final heard = LinkBackend(
          (_) async => client,
        ).open('chat/1', 'chat.follow').listen(null);
        time.elapse(const Duration(seconds: 1));
        expect(stream.disposed, 0);
        heard.cancel();
        time.elapse(const Duration(minutes: 5));
        expect(stream.disposed, 1);
        expect(client.asked, hasLength(1));
      });
    });

    test('left while it was being opened is freed when it comes', () {
      fakeAsync((time) {
        final stream = FakeStream(_frames([_ready('0')]), holds: true);
        final gate = Completer<void>();
        final client = FakeClient(const {}, streams: {'chat.follow': stream})
          ..gate = gate.future;
        final heard = LinkBackend(
          (_) async => client,
        ).open('chat/1', 'chat.follow').listen(null);
        time.flushMicrotasks();
        heard.cancel();
        gate.complete();
        time.elapse(const Duration(minutes: 1));
        expect(stream.disposed, 1);
        expect(client.asked, hasLength(1));
      });
    });

    test('that is not known here is a mistake of the app\'s', () {
      expect(
        () => LinkBackend(
          (_) async => FakeClient(const {}),
        ).open('chat/1', 'chat.other'),
        throwsArgumentError,
      );
    });
  });

  group('a file', () {
    final whole = Uint8List.fromList(List.generate(40, (i) => i));

    Future<Download> get(FakeStream stream, [FakeClient? client]) =>
        LinkBackend(
          (_) async =>
              client ?? FakeClient(const {}, streams: {'page': stream}),
        ).download('library/1', 'page', {'page': 2, 'size': null});

    test(
      'is the bytes of the service\'s stream, which is then freed',
      () async {
        final stream = FakeStream(whole, chunk: 16);
        final client = FakeClient(const {}, streams: {'page': stream});
        final file = await get(stream, client);
        expect(client.asked.single.args, {'page': 2}, reason: 'none unsaid');
        expect((file.length, file.type), (null, ''));
        expect(await file.bytes.expand((b) => b).toList(), whole);
        expect(stream.finished, 1);
        expect(stream.disposed, 1);
      },
    );

    test('comes though this side could not be ended', () async {
      final stream = FakeStream(whole, breaksOnFinish: true);
      final file = await get(stream);
      expect(await file.bytes.expand((b) => b).toList(), whole);
    });

    test('that is refused says so before it begins', () async {
      final client = FakeClient(
        const {},
        streams: {
          'page': const LinkError(
            fault: FaultCode.app,
            message: 'bad_range: page 9',
          ),
        },
      );
      await expectLater(
        get(FakeStream(whole), client),
        throwsA(_refused('bad_range')),
      );
    });

    test('the service gives up on ends with an error of its own', () async {
      final stream = FakeStream(
        whole,
        breaksAfter: 16,
        broken: const LinkError(streamCode: 1, message: 'the method failed'),
      );
      final file = await get(stream);
      await expectLater(
        file.bytes,
        emitsInOrder([
          hasLength(16),
          emitsError(_refused('unavailable', offline: true)),
          emitsDone,
        ]),
      );
      expect(stream.disposed, 1);
    });

    test('cut short ends with an error, and is freed', () async {
      final stream = FakeStream(whole, chunk: 16, breaksAfter: 16);
      final file = await get(stream);
      await expectLater(
        file.bytes,
        emitsInOrder([
          hasLength(16),
          emitsError(_refused('unreachable', offline: true)),
          emitsDone,
        ]),
      );
      expect(stream.disposed, 1);
    });

    test('given up on is freed, begun or not', () async {
      final never = FakeStream(whole);
      final file = await get(never);
      file
        ..cancel()
        ..cancel();
      expect(never.disposed, 1);
      await expectLater(file.bytes, emitsError(_refused('cancelled')));
      expect(never.disposed, 1);

      final begun = FakeStream(whole, chunk: 16);
      final half = await get(begun);
      final got = <int>[];
      Object? error;
      try {
        await for (final part in half.bytes) {
          got.addAll(part);
          half.cancel();
        }
      } catch (e) {
        error = e;
      }
      expect(got, hasLength(16));
      expect(error, _refused('cancelled'));
      expect(begun.disposed, 1);
    });

    test('nobody listens to any more is freed', () async {
      final stream = FakeStream(whole, chunk: 16);
      final file = await get(stream);
      expect(await file.bytes.first, hasLength(16));
      expect(stream.disposed, 1);
    });
  });

  group('a file sent', () {
    final kept = {
      'entry': {'name': 'a.txt', 'size': 6},
    };
    Stream<List<int>> parts([int count = 2]) => Stream.fromIterable([
      for (var i = 0; i < count; i++) Uint8List.fromList([i, i, i]),
    ]);

    Transfer put(
      LinkStream stream, {
      FakeClient? client,
      Stream<List<int>>? bytes,
      int length = 6,
      Duration refusal = const Duration(seconds: 10),
    }) =>
        LinkBackend(
          (_) async => client ?? FakeClient(const {}, streams: {'put': stream}),
          refusal: refusal,
        ).upload(
          'pub-drive/1',
          'put',
          bytes ?? parts(),
          name: 'a.txt',
          type: 'text/plain',
          length: length,
          args: {'place': 'Family', 'path': 'a.txt', 'replace': null},
        );

    test('is its size, its bytes, the end, and then the answer', () async {
      final stream = FakeStream(_cbor(kept), chunk: 5);
      final client = FakeClient(const {}, streams: {'put': stream});
      final sent = put(stream, client: client);
      final told = sent.progress.toList();
      expect(await sent.done, kept);
      expect(client.asked.single.args, {
        'place': 'Family',
        'path': 'a.txt',
        'size': 6,
      });
      expect(stream.written, [
        [0, 0, 0],
        [1, 1, 1],
      ]);
      expect(stream.finished, 1);
      expect(stream.disposed, 1);
      expect(await told, [3, 6]);
    });

    test('is written and counted in small parts', () async {
      final stream = FakeStream(_cbor(kept));
      const length = (256 << 10) * 2 + 1;
      final sent = put(
        stream,
        bytes: Stream.value(Uint8List(length)),
        length: length,
      );
      final told = sent.progress.toList();
      await sent.done;
      expect(await told, [256 << 10, 512 << 10, length]);
    });

    test('that has nothing in it is sent all the same', () async {
      final stream = FakeStream(_cbor(kept));
      final sent = put(stream, bytes: const Stream.empty(), length: 0);
      expect(await sent.done, kept);
      expect((stream.written.length, stream.finished), (0, 1));
    });

    test('refused before it began costs none of its bytes', () async {
      var read = false;
      final sent = put(
        FakeStream(Uint8List(0)),
        client: FakeClient(
          const {},
          streams: {
            'put': const LinkError(
              fault: FaultCode.app,
              message: 'conflict: a.txt is there',
            ),
          },
        ),
        bytes: () async* {
          read = true;
          yield Uint8List(6);
        }(),
      );
      await expectLater(sent.done, throwsA(_refused('conflict')));
      expect(read, isFalse);
    });

    test('refused on the way fails as the service says', () async {
      final refusal = _cbor({
        'error': {'code': 'storage', 'detail': 'the disk is full'},
      });
      for (final stream in [FakeStream(refusal), _Deaf(refusal, reads: 1)]) {
        await expectLater(put(stream).done, throwsA(_refused('storage')));
        expect(stream.disposed, 1);
      }
    });

    test('cut off without an answer is not told as kept', () async {
      for (final stream in [
        _Deaf(Uint8List(0)),
        FakeStream(Uint8List(0)),
        FakeStream(_cbor(kept), breaksAfter: 2),
      ]) {
        await expectLater(
          put(stream).done,
          throwsA(_refused('unreachable', offline: true)),
        );
        expect(stream.disposed, 1);
      }
    });

    test('that could not be written waits only so long for a refusal, and '
        'one that was as long as it takes', () async {
      const soon = Duration(milliseconds: 20);
      // The service keeps its side open, and has nothing to say.
      final stream = _Deaf(Uint8List(0), holds: true);
      await expectLater(
        put(stream, refusal: soon).done,
        throwsA(_refused('unreachable', offline: true)),
      );
      expect((stream.finished, stream.disposed), (0, 1));

      final refuses = _Deaf(
        _cbor({
          'error': {'code': 'storage', 'detail': 'no space left'},
        }),
        after: soon ~/ 4,
      );
      await expectLater(
        put(refuses, refusal: soon * 10).done,
        throwsA(_refused('storage')),
      );

      final slow = _Deaf(_cbor(kept), reads: 2, after: soon * 5);
      expect(await put(slow, refusal: soon).done, kept);
    });

    test('that is not as long as it was is not ended', () async {
      for (final count in [1, 3]) {
        final stream = FakeStream(_cbor(kept));
        await expectLater(
          put(stream, bytes: parts(count)).done,
          throwsA(_refused('unreadable')),
        );
        expect((stream.finished, stream.disposed), (0, 1));
      }
    });

    test('that this device cannot read is no fault of the home', () async {
      final stream = FakeStream(_cbor(kept));
      await expectLater(
        put(stream, bytes: Stream.error(StateError('a folder'))).done,
        throwsA(_refused('unreadable')),
      );
      expect((stream.finished, stream.disposed), (0, 1));
    });

    test('given up on is freed, and never ended', () async {
      final stream = FakeStream(_cbor(kept));
      final sent = put(stream);
      sent.progress.listen((_) => sent.cancel());
      await expectLater(sent.done, throwsA(_refused('cancelled')));
      await pumpEventQueue();
      expect(stream.written, hasLength(1));
      expect((stream.finished, stream.disposed), (0, 1));

      final early = FakeStream(_cbor(kept));
      final never = put(early)..cancel();
      await expectLater(never.done, throwsA(_refused('cancelled')));
      await pumpEventQueue();
      expect((early.written.length, early.disposed), (0, 1));
    });

    test('to a method that is not known here is a mistake of the app\'s', () {
      expect(
        () => LinkBackend((_) async => FakeClient(const {})).upload(
          'chat/1',
          'put',
          const Stream.empty(),
          name: 'a',
          type: '',
          length: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}

// The home's services as the shell gives them to its apps: kuri_shell's
// Backend, over Kuri Link. The wire is each service's own and stays as it
// is; what an app sees is the same whichever shell it runs in.

import 'dart:async';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:kuri_link/kuri_link.dart' hide Backend;
import 'package:kuri_shell/kuri_shell.dart';

import 'home_app.dart';

/// How one service writes a stream, and how it is asked to go on with one.
abstract interface class StreamWire {
  /// The arguments that open it: the app's own, and where to go on from.
  Map<String, Object?> asked(Map<String, Object?> args, String? from);

  /// What one item of it says; [resume] is the last given before it.
  Told read(Map<String, Object?> item, String? resume);

  /// Whether opening it again may mend a refusal of the service's own.
  bool passes(String code);
}

/// What an item says: an [Event], or that the stream ends and why.
sealed class Told {}

final class Tells extends Told {
  Tells(this.event);
  final Event event;
}

final class Ends extends Told {
  Ends(this.why);
  final BackendError why;
}

/// `chat.follow`, as kuri-dot writes it: `{event, cursor?, …}`. It ends each
/// minute, so that the home is asked again whether the device may listen.
final class ChatWire implements StreamWire {
  const ChatWire();

  @override
  Map<String, Object?> asked(Map<String, Object?> args, String? from) => {
    ...args,
    'after': from,
  };

  @override
  Told read(Map<String, Object?> item, String? resume) {
    switch (item) {
      case {'event': 'end', 'fault': final String fault}:
        return Ends(_refusal(DepotFault.parse(fault)));
      // Only a heartbeat carries no cursor, and it is never the first.
      case {'event': final String kind}:
        final at = item['cursor'] ?? resume;
        if (at is! String) break;
        return Tells(
          Event(
            resume: at,
            kind: kind,
            data: {...item}
              ..remove('event')
              ..remove('cursor'),
          ),
        );
    }
    throw const BackendError('bad_answer', message: 'not an event of chat');
  }

  /// Its storage failed, as it may for a moment.
  @override
  bool passes(String code) => code == 'storage';
}

/// How one service takes a file, and what it says once it has it.
abstract interface class FileWire {
  /// The arguments that open the stream: the app's own, and what the service
  /// wants to know of the file.
  Map<String, Object?> asked(
    Map<String, Object?> args, {
    required String name,
    required String type,
    required int length,
  });

  /// What [reply], the one answer behind the bytes, tells the app; a
  /// [BackendError] where the file was not kept.
  Object? read(Map<String, Object?> reply);
}

/// `put`, as pub's services take a file: its size first, then an answer that
/// has an `error`, or else says what became of it.
final class PutWire implements FileWire {
  const PutWire();

  @override
  Map<String, Object?> asked(
    Map<String, Object?> args, {
    required String name,
    required String type,
    required int length,
  }) => {...args, 'size': length};

  @override
  Object? read(Map<String, Object?> reply) => switch (reply) {
    {'error': {'code': final String code, 'detail': final String detail}} =>
      throw BackendError(code, message: detail),
    {'error': _} => throw const BackendError(
      'bad_answer',
      message: 'not an error of put',
    ),
    _ => reply,
  };
}

class LinkBackend implements Backend {
  /// [reach] gives a client of the home's service of a name.
  LinkBackend(
    Future<LinkClient> Function(String service) reach, {
    this.wires = const {('chat/1', 'chat.follow'): ChatWire()},
    this.takes = const {('pub-drive/1', 'put'): PutWire()},
    this.silence = const Duration(seconds: 50),
    this.steady = const Duration(seconds: 5),
    this.longest = const Duration(seconds: 30),
    this.refusal = const Duration(seconds: 10),
  }) : _reach = reach;

  final Future<LinkClient> Function(String service) _reach;

  /// The streams there are, by contract and method.
  final Map<(String, String), StreamWire> wires;

  /// The methods that take a file, by contract and method.
  final Map<(String, String), FileWire> takes;

  /// How long a stream may say nothing before it is taken for cut: more than
  /// two heartbeats of the slowest service.
  final Duration silence;

  /// A stream that lasted less than this did not work, however it ended, and
  /// the next is waited for: a second, then twice as long each time, [longest]
  /// at most.
  final Duration steady;
  final Duration longest;

  /// How long the answer to a file is waited for once writing it failed. A
  /// service that refuses has said so by then; one whose stream broke never
  /// will.
  final Duration refusal;

  final _apps = <String, HomeApp>{};

  HomeApp _app(String contract) => _apps[contract] ??= HomeApp.reaching(() {
    final service = contract.substring(0, contract.lastIndexOf('/'));
    return _reach(service);
  });

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    try {
      return _value(await _app(contract).ask(method, _map(args)));
    } catch (e) {
      throw _error(e);
    }
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    final wire = wires[(contract, method)];
    if (wire == null) {
      throw ArgumentError('$contract has no stream $method that is known here');
    }
    return _Followed(
      wire: wire,
      open: (resume) =>
          _app(contract).open(method, wire.asked(_map(args), resume)),
      from: from,
      limits: this,
    ).events;
  }

  @override
  Transfer upload(
    String contract,
    String method,
    Stream<List<int>> bytes, {
    required String name,
    required String type,
    required int length,
    Object? args,
  }) {
    final wire = takes[(contract, method)];
    if (wire == null) {
      throw ArgumentError('$contract takes no file by $method known here');
    }
    return _Sending(
      open: () => _app(contract).open(
        method,
        wire.asked(_map(args), name: name, type: type, length: length),
      ),
      bytes: bytes,
      length: length,
      read: wire.read,
      refusal: refusal,
    );
  }

  /// The bytes of one stream of the service's, which says neither how many
  /// there are nor of what type.
  @override
  Future<Download> download(
    String contract,
    String method, [
    Object? args,
  ]) async {
    try {
      return _Fetched(await _app(contract).open(method, _map(args)));
    } catch (e) {
      throw _error(e);
    }
  }
}

/// A file on its way to a service: its bytes, the end, then the answer.
class _Sending implements Transfer {
  _Sending({
    required this.open,
    required this.bytes,
    required this.length,
    required this.read,
    required this.refusal,
  }) {
    // Whoever only watches the progress is told nothing by an error here.
    _done.future.ignore();
    unawaited(_send());
  }

  final Future<LinkStream> Function() open;
  final Stream<List<int>> bytes;
  final int length;
  final Object? Function(Map<String, Object?> reply) read;
  final Duration refusal;

  /// The most that is written at once, which is how finely it is counted.
  static const _part = 256 << 10;

  /// The largest answer there may be.
  static const _longest = 1 << 20;

  final _progress = StreamController<int>.broadcast();
  final _done = Completer<Object?>();
  LinkStream? _stream;

  @override
  Stream<int> get progress => _progress.stream;
  @override
  Future<Object?> get done => _done.future;

  @override
  void cancel() => _end(error: const BackendError('cancelled'));

  /// Once, whatever comes after. A stream let go of before its end is a file
  /// the service does not keep.
  void _end({Object? answer, Object? error}) {
    if (_done.isCompleted) return;
    error == null ? _done.complete(answer) : _done.completeError(error);
    _stream?.dispose();
    unawaited(_progress.close());
  }

  Future<void> _send() async {
    try {
      final stream = await open();
      if (_done.isCompleted) return stream.dispose();
      _stream = stream;
      // A service that refuses says so and reads no further: its answer, not
      // the write that failed, is what became of the file.
      Object? failed;
      try {
        await _write(stream);
        if (_done.isCompleted) return;
        await stream.finish();
      } on BackendError {
        rethrow;
      } catch (e) {
        failed = e;
      }
      final answer = _answer(stream, failed);
      _end(
        answer: read(
          failed == null
              ? await answer
              : await answer.timeout(refusal, onTimeout: () => throw failed!),
        ),
      );
    } catch (e) {
      _end(error: _error(e));
    }
  }

  Future<void> _write(LinkStream stream) async {
    var sent = 0;
    final parts = StreamIterator(bytes);
    try {
      while (await _next(parts)) {
        final part = parts.current;
        if (sent + part.length > length) throw _changed;
        for (var at = 0; at < part.length; at += _part) {
          final end = at + _part < part.length ? at + _part : part.length;
          await stream.write(data: part.sublist(at, end));
          if (_done.isCompleted) return;
          _progress.add(sent += end - at);
        }
      }
    } finally {
      await parts.cancel();
    }
    if (sent < length) throw _changed;
  }

  static const _changed = BackendError(
    'unreadable',
    message: 'the file is not as long as it was',
  );

  /// It is the device's to give, and no fault of the home's if it cannot.
  Future<bool> _next(StreamIterator<List<int>> parts) async {
    try {
      return await parts.moveNext();
    } on BackendError {
      rethrow;
    } catch (e) {
      throw BackendError('unreadable', message: '$e');
    }
  }

  Future<Map<String, Object?>> _answer(
    LinkStream stream,
    Object? failed,
  ) async {
    final reply = BytesBuilder(copy: false);
    try {
      while (true) {
        final part = await stream.read(max: 1 << 16);
        if (part.isEmpty) break;
        reply.add(part);
        if (reply.length > _longest) {
          throw const FormatException('an answer without end');
        }
      }
    } on LinkError {
      if (failed != null) throw failed;
      rethrow;
    }
    if (reply.isEmpty) {
      throw failed ?? const LinkError(message: 'it ended without an answer');
    }
    return switch (_value(cbor.decode(reply.takeBytes()))) {
      final Map<String, Object?> answer => answer,
      _ => throw const FormatException('an answer that is not a map'),
    };
  }
}

class _Fetched implements Download {
  _Fetched(this._stream);

  final LinkStream _stream;
  var _begun = false;
  var _cancelled = false;
  var _freed = false;

  @override
  int? get length => null;

  @override
  String get type => '';

  /// A connection that is cut fails to be read. Of a service that fails on the
  /// way, Kuri Link 0.8.0 does not tell: the file looks whole there, which only
  /// an app that knows its size can see. Its next version tells the two apart.
  @override
  late final Stream<List<int>> bytes = _read();

  Stream<List<int>> _read() async* {
    _begun = true;
    try {
      // Nothing goes the other way. The file comes whether or not the end of
      // this side reaches the service.
      try {
        await _stream.finish();
      } catch (_) {}
      while (true) {
        final part = _cancelled ? null : await _stream.read(max: 1 << 18);
        if (part == null || _cancelled) throw const BackendError('cancelled');
        if (part.isEmpty) return;
        yield part;
      }
    } catch (e) {
      throw _error(e);
    } finally {
      _free();
    }
  }

  /// At once, not when the garbage collector comes by.
  void _free() {
    if (!_freed) _stream.dispose();
    _freed = true;
  }

  @override
  void cancel() {
    _cancelled = true;
    if (!_begun) _free();
  }
}

Map<String, Object?> _map(Object? args) => switch (args) {
  null => const {},
  Map() => args.cast<String, Object?>(),
  _ => throw ArgumentError('arguments are a map: ${args.runtimeType}'),
};

BackendError _refusal(DepotFault fault) =>
    BackendError(fault.code, message: fault.detail);

/// What went wrong, in the one shape an app is told of it.
BackendError _error(Object e) => switch (e) {
  BackendError() => e,
  DepotFault() => _refusal(e),
  LinkError(fault: FaultCode.denied) => BackendError(
    'denied',
    message: e.message,
  ),
  LinkError(fault: FaultCode.methodNotFound) => BackendError(
    'no_such_method',
    message: e.message,
  ),
  LinkError(fault: FaultCode.badRequest) => BackendError(
    'bad_request',
    message: e.message,
  ),
  LinkError(fault: FaultCode.unsupportedVersion) => BackendError(
    'unsupported_version',
    message: e.message,
  ),
  // The home answered, and the service is not running.
  LinkError(fault: FaultCode.unavailable) => BackendError(
    'unavailable',
    message: e.message,
    offline: true,
  ),
  LinkError(fault: FaultCode.unknown) => BackendError(
    'unknown',
    message: e.message,
  ),
  LinkError() when homeAnswered(e) => BackendError(
    'unavailable',
    message: e.message,
    offline: true,
  ),
  FormatException() => BackendError('bad_answer', message: e.message),
  // The home could not be reached, or the way there broke.
  _ => BackendError('unreachable', message: '$e', offline: true),
};

/// Whether the home itself answered with [why], if only to refuse, or to say
/// that it has no such service. Of the last Kuri Link tells in words alone,
/// which its own tests hold it to.
bool homeAnswered(Object why) =>
    why is LinkError &&
    (why.fault != null ||
        why.message.contains('it answered, but does not serve that app'));

/// Opening again may mend these: nothing was answered.
bool _passes(BackendError e) => e.offline || e.code == 'unknown';

/// What was decoded, as a [Backend]'s values are to be.
Object? _value(CborValue decoded) {
  final value = _plain(decoded);
  checkValue(value);
  return value;
}

Object? _plain(CborValue v) => switch (v) {
  CborNull() || CborUndefined() => null,
  CborBool(:final value) => value,
  CborInt() => _int(v.toBigInt()),
  CborFloat(:final value) => value,
  CborString() => v.toString(),
  CborList() => [for (final each in v) _plain(each)],
  CborMap() => {
    for (final MapEntry(:key, :value) in v.entries) _key(key): _plain(value),
  },
  _ => throw BackendError('bad_answer', message: 'a ${v.runtimeType}'),
};

String _key(CborValue key) => key is CborString
    ? key.toString()
    : throw BackendError('bad_answer', message: 'a map key that is $key');

int _int(BigInt n) => n.abs() <= BigInt.from(maxSafeInteger)
    ? n.toInt()
    : throw BackendError('bad_answer', message: 'integer past 2^53: $n');

/// Cuts a stream into its items: each its length in four bytes, the highest
/// first, then CBOR.
class FrameReader {
  /// The most one item may be. A length past it is no length: the stream is
  /// not what it should be.
  static const largest = 1 << 20;

  final _held = BytesBuilder(copy: false);
  int? _wanted;

  /// Whether some of an item came, and not all of it.
  bool get midItem => _held.isNotEmpty || _wanted != null;

  /// Takes [bytes]; returns the items they complete, in order.
  List<Map<String, Object?>> add(Uint8List bytes) {
    _held.add(bytes);
    final items = <Map<String, Object?>>[];
    while (_held.length >= (_wanted ?? 4)) {
      final all = _held.takeBytes();
      final wanted = _wanted;
      final end = wanted ?? 4;
      if (wanted == null) {
        final length = ByteData.sublistView(all).getUint32(0);
        if (length > largest) {
          throw FormatException('an item of $length bytes');
        }
        _wanted = length;
      } else {
        _wanted = null;
        final item = _value(cbor.decode(all.sublist(0, end)));
        if (item is! Map<String, Object?>) {
          throw const FormatException('an item that is not a map');
        }
        items.add(item);
      }
      _held.add(Uint8List.sublistView(all, end));
    }
    return items;
  }
}

/// One stream as an app sees it, over as many of the service's as it takes.
class _Followed {
  _Followed({
    required this.wire,
    required this.open,
    required String? from,
    required this.limits,
  }) : _resume = from {
    _out = StreamController(
      onListen: () => unawaited(_follow()),
      onCancel: () {
        _gone.complete();
        _free();
      },
    );
  }

  final StreamWire wire;
  final Future<LinkStream> Function(String? resume) open;
  final LinkBackend limits;

  late final StreamController<Event> _out;
  Stream<Event> get events => _out.stream;

  /// The last resume given: where the next stream goes on.
  String? _resume;

  /// Whether the app was told `ready`, which it is once.
  var _ready = false;

  final _gone = Completer<void>();
  LinkStream? _stream;

  void _free() {
    _stream?.dispose();
    _stream = null;
  }

  Future<void> _follow() async {
    var failed = 0;
    while (!_gone.isCompleted) {
      final since = Stopwatch()..start();
      try {
        await _once();
      } catch (e, at) {
        final error = _error(e);
        if (_gone.isCompleted) return;
        if (!_passes(error) && !wire.passes(error.code)) {
          _out.addError(error, at);
          unawaited(_out.close());
          return;
        }
      } finally {
        _free();
      }
      failed = since.elapsed < limits.steady ? failed + 1 : 0;
      if (failed > 0) await _wait(failed);
    }
  }

  Future<void> _wait(int failed) {
    final wait = Duration(seconds: 1 << (failed - 1).clamp(0, 10));
    return Future.any([
      Future<void>.delayed(wait < limits.longest ? wait : limits.longest),
      _gone.future,
    ]);
  }

  /// One stream of the service's, until it ends.
  Future<void> _once() async {
    final stream = await open(_resume);
    if (_gone.isCompleted) return stream.dispose();
    _stream = stream;
    final reader = FrameReader();
    while (true) {
      final bytes = await stream
          .read(max: 64 << 10)
          .timeout(
            limits.silence,
            onTimeout: () => throw const LinkError(message: 'it went silent'),
          );
      if (_gone.isCompleted) return;
      if (bytes.isEmpty) break;
      for (final item in reader.add(bytes)) {
        switch (wire.read(item, _resume)) {
          case Ends(:final why):
            throw why;
          case Tells(:final event):
            _resume = event.resume;
            if (event.isReady && _ready) continue;
            _ready = _ready || event.isReady;
            _out.add(event);
        }
      }
    }
    // Cut off, not ended: what is missing comes from the last resume.
    if (reader.midItem) throw const LinkError(message: 'cut within an item');
  }
}

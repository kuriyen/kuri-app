import 'dart:async';

/// How a package reaches its service, by contract and method
/// (`chat/1`, `messages.list`). The shell picks the transport and the
/// encoding (JSON or CBOR); the package sees values.
///
/// Values are JSON-shaped only: Map with String keys, List, String, num,
/// bool, null. No bytes: those go by [upload] and [download].
/// Integers stay within 2^53, as Dart on the web holds them in a double: a
/// contract sends a larger number as a String, and an answer with a larger
/// integer fails with `bad_answer`, never rounded.
///
/// The shell never retries [call]: a create carries an idempotency key the
/// package makes, and the package retries with the same key. It
/// does reconnect [open].
abstract interface class Backend {
  Future<Object?> call(String contract, String method, [Object? args]);

  /// A stream of events. The first is `ready`, with the resume it starts
  /// at: [from], or now where there is none. What came after that follows,
  /// then whatever comes, as events of the contract's own kinds, and
  /// `heartbeat`s while there is nothing else.
  ///
  /// The shell opens it again whenever it ends or is cut, from the last
  /// resume it gave: the package sees no gap. It ends for the package only
  /// with a [BackendError] that opening it again would not mend. One of them
  /// is `resume_expired`: what was missed is not to be had any more, and the
  /// package reads everything again.
  ///
  /// However a service writes its events, this is what a package sees. The
  /// shell that carries a contract turns them into these.
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  });

  /// Sends a file to [method] of [contract], with [args] beside it as a
  /// call's. [Transfer.done] gives what the method answers, as [call]
  /// does: a message's attachment, a drive's file.
  Transfer upload(
    String contract,
    String method,
    Stream<List<int>> bytes, {
    required String name,
    required String type,
    required int length,
    Object? args,
  });

  /// Gets a file from [method] of [contract], asked with [args] as a call
  /// is: a message's attachment, a page of a book. Answers once the file has
  /// begun, and what refuses it is a [BackendError] here.
  Future<Download> download(String contract, String method, [Object? args]);
}

/// One event of a stream. [resume] is opaque: given back as `from`, the
/// stream goes on after it. Streams resume each on their own.
final class Event {
  const Event({required this.resume, required this.kind, this.data});

  final String resume;

  /// `ready`, `heartbeat`, or the contract's own kind.
  final String kind;
  final Object? data;

  bool get isReady => kind == 'ready';
  bool get isHeartbeat => kind == 'heartbeat';
}

/// The one shape every refusal has (`{"code", "message", "request_id"}`), and
/// a `reason` where the service tells several of one code apart.
final class BackendError implements Exception {
  const BackendError(
    this.code, {
    this.reason,
    this.message,
    this.requestId,
    this.retryAfter,
    this.offline = false,
  });

  /// The contract's code: `not_found`, `rate_limited`, `resume_expired`,
  /// `bad_answer` (the answer broke the rules above), …
  final String code;

  /// Which of the refusals of [code] it is, for an app to know it by and say
  /// in its own words. Null where the service does not say.
  final String? reason;
  final String? message;
  final String? requestId;

  /// How long the service asks to be left before it is asked again.
  final Duration? retryAfter;

  /// No answer came. What was asked may have been done all the same, its
  /// answer lost on the way.
  final bool offline;

  @override
  String toString() =>
      'BackendError($code${reason == null ? '' : ' ($reason)'}'
      '${message == null ? '' : ': $message'})';
}

/// A file on its way up.
abstract interface class Transfer {
  /// Bytes sent so far.
  Stream<int> get progress;

  /// What the method answered; a [BackendError] if it failed, or, once
  /// cancelled, one whose code is `cancelled`.
  Future<Object?> get done;

  void cancel();
}

/// A file on its way down.
abstract interface class Download {
  /// Null where the service does not say.
  int? get length;

  /// Its media type; empty where the service does not say.
  String get type;

  /// Listened to once. Where there is a [length], count them: that they end
  /// is then no proof that they are all there. Where there is none, a file cut
  /// short ends with a [BackendError].
  Stream<List<int>> get bytes;

  /// Gives up on what has not come yet: [bytes] ends with `cancelled`.
  void cancel();
}

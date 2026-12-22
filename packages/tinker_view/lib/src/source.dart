/// The conversation as the app that shows it reaches it: the methods of
/// `docs/tinker.md`, "The methods". The app writes this over whatever link it
/// has. Nothing in this package opens a connection, a file or a page.
abstract interface class TinkerSource {
  /// `open follow`: each item, decoded, as the map of one key it is, the
  /// welcome first. The stream closes when the other side closes it, as it
  /// does after a minute. Refused, it ends in a [TinkerFault]; any other error
  /// is a link that broke.
  Stream<Map<String, Object?>> follow({String? log, int? since});

  /// `call say` in the conversation [log], and the `message` of its reply.
  /// Any error but a [TinkerFault] leaves open whether the words were taken.
  Future<String> say(String text, {required String log});

  /// `call answer`: whether the assistant may do what [question] of [log]
  /// asks.
  Future<void> answer({
    required String log,
    required String question,
    required bool allow,
  });

  /// `call stop`: ends [turn] of [log].
  Future<void> stop({required String log, required String turn});

  /// `call link`, and its reply, decoded: asks for the person's Tinker. Where
  /// there is no such method it fails with [TinkerFault.unknownHere], as the
  /// two below do.
  Future<Map<Object?, Object?>> link();

  /// `call linking`, and its reply: how that question stands.
  Future<Map<Object?, Object?>> linking();

  /// `call stop_linking`, and its reply: takes the question back.
  Future<Map<Object?, Object?>> stopLinking();
}

/// Why something was refused, by its name in `docs/tinker.md`, "Faults".
class TinkerFault implements Exception {
  /// A refusal named [name].
  const TinkerFault(this.name, [this.why = '']);

  /// Not one of the server's: the app could not reach it, so that nothing
  /// was sent.
  static const unreachable = TinkerFault('unreachable');

  /// Not one of the bridge's either: it is older than what was asked of it,
  /// or was set up without it.
  static const unknownHere = TinkerFault('no_such_method');

  /// `not_found`, `busy` and so on.
  final String name;

  /// The server's own words on it.
  final String why;

  @override
  bool operator ==(Object other) =>
      other is TinkerFault && other.name == name && other.why == why;

  @override
  int get hashCode => Object.hash(name, why);

  @override
  String toString() => why.isEmpty ? name : '$name: $why';
}

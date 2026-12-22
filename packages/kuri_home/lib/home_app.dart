// One of the home's applications, as a page speaks to it: requests by a
// method's name, in CBOR, and its refusals as [DepotFault]s. Which methods
// there are is for the client of each application to say.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:kuri_link/kuri_link.dart';

/// An application refused a request: `code` is one of the contract's fault
/// codes (docs/contract.md, section 4), `detail` is for people.
class DepotFault implements Exception {
  const DepotFault(this.code, this.detail);

  final String code;
  final String detail;

  /// A fault's message is always `<code>: <detail>`.
  static DepotFault parse(String message) {
    final at = message.indexOf(': ');
    return at < 0
        ? DepotFault(message, '')
        : DepotFault(message.substring(0, at), message.substring(at + 2));
  }

  @override
  String toString() => detail.isEmpty ? code : '$code: $detail';
}

class HomeApp {
  /// Through `client`, already open.
  HomeApp(LinkClient client) : _client = client, _reach = null;

  /// Reached at the first request, and again at the next if reaching it
  /// failed. Once reached, Kuri Link dials again by itself.
  HomeApp.reaching(Future<LinkClient> Function() reach) : _reach = reach;

  final Future<LinkClient> Function()? _reach;
  LinkClient? _client;
  Future<LinkClient>? _reaching;

  /// Reaches it now, for whoever has to know that it is there.
  Future<void> reached() async => _client ?? await _reached();

  /// Once for all who ask while it is on its way.
  Future<LinkClient> _reached() => _reaching ??= _reach!()
      .then((client) => _client = client)
      .whenComplete(() => _reaching = null);

  /// `args` without the ones that are null, which the contract leaves out.
  static Uint8List _encoded(Map<String, Object?> args) =>
      Uint8List.fromList(cbor.encode(CborValue({...args}..removeWhere(_none))));

  static bool _none(String _, Object? value) => value == null;

  /// Calls `method`, and reads its reply.
  Future<Object?> call(
    String method, [
    Map<String, Object?> args = const {},
  ]) async => (await ask(method, args)).toObject();

  /// [call], its reply as CBOR has it: bytes apart from a list of numbers.
  Future<CborValue> ask(
    String method, [
    Map<String, Object?> args = const {},
  ]) => _refusals(
    (client) async => cbor.decode(
      await client.call(method: method, argsCbor: _encoded(args)),
    ),
  );

  /// Opens `method`, a stream. It is a handle on a Rust object: whoever has
  /// it frees it with `dispose` once it is done, or it stays open until the
  /// garbage collector comes by.
  Future<LinkStream> open(
    String method, [
    Map<String, Object?> args = const {},
  ]) => _refusals(
    (client) => client.open(method: method, argsCbor: _encoded(args)),
  );

  Future<T> _refusals<T>(Future<T> Function(LinkClient client) ask) async {
    final client = _client ?? await _reached();
    try {
      return await ask(client);
    } on LinkError catch (e) {
      if (e.fault == FaultCode.app) throw DepotFault.parse(e.message);
      rethrow;
    }
  }
}

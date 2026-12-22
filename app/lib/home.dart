// Reaching the home's depot: pairing by a browser ticket, and what the front
// end keeps between visits.

import 'dart:convert';
import 'dart:typed_data';

import 'package:kuri_link/kuri_link.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'depot.dart';
import 'library_client.dart' show libraryApp;

/// What the front end keeps between visits: its key and the home's address.
/// In a web page that is the origin's local storage, which only this origin
/// reads; clearing the site's data means pairing again.
class Keep {
  Keep(this._prefs);

  static const _key = 'kuri-pub.key';
  static const _home = 'kuri-pub.home';

  final SharedPreferences _prefs;

  static Future<Keep> open() async =>
      Keep(await SharedPreferences.getInstance());

  /// Reads again what another tab of this page may have kept since.
  Future<void> reload() => _prefs.reload();

  Uint8List? get key {
    final text = _prefs.getString(_key);
    return text == null ? null : base64.decode(text);
  }

  PeerAddr? get home {
    final text = _prefs.getString(_home);
    if (text == null) return null;
    final m = jsonDecode(text) as Map<String, dynamic>;
    return PeerAddr(
      id: m['id'] as String,
      addrs: (m['addrs'] as List).cast<String>(),
      relays: (m['relays'] as List).cast<String>(),
    );
  }

  Future<void> save(Uint8List key, PeerAddr home) async {
    await _prefs.setString(_key, base64.encode(key));
    await _prefs.setString(
      _home,
      jsonEncode({'id': home.id, 'addrs': home.addrs, 'relays': home.relays}),
    );
  }
}

/// Redeems a browser ticket for `key` and returns the home's address.
///
/// Pairing needs only the key, to sign with, so this node binds to no relay:
/// a relay that carries only paired keys refuses a node bound to it before
/// its key is paired. The ticket's short-lived node does the relay work.
///
/// Throws [DamagedTicket] if `ticket` is not one, before anything is sent.
Future<PeerAddr> pair(Uint8List key, String ticket) async {
  try {
    ticketBackEnd(ticket: ticket);
  } on LinkError catch (e) {
    throw DamagedTicket(e.message);
  }
  final node = await LinkNode.startWithKey(key: key, relays: const []);
  try {
    return await node.pair(ticket: ticket);
  } finally {
    await node.shutdown();
  }
}

/// What [pair] throws for text that is not a ticket.
class DamagedTicket implements Exception {
  const DamagedTicket(this.why);
  final String why;

  @override
  String toString() => 'DamagedTicket: $why';
}

/// The depot, open: the node bound to the home's relays, and the client.
class Connection {
  Connection(this.node, this.depot, this.home);

  final LinkNode node;
  final Depot depot;
  final PeerAddr home;

  /// A client of the home's library, app `pub-library`, behind the same
  /// gateway. A page whose pairing does not include it is refused at its
  /// first request.
  Future<LinkClient> library() => node.connect(peer: home, app: libraryApp);

  /// Binds this device's node to the relays of `home`, an address [pair]
  /// returned, and opens the depot on it.
  static Future<Connection> open(Uint8List key, PeerAddr home) async {
    if (home.relays.isEmpty) {
      throw StateError(
        'the home names no relay, and a page has no other way in',
      );
    }
    final node = await LinkNode.startWithKey(key: key, relays: home.relays);
    try {
      final client = await node.connect(peer: home, app: app);
      return Connection(node, Depot(client), home);
    } catch (_) {
      await node.shutdown();
      rethrow;
    }
  }
}

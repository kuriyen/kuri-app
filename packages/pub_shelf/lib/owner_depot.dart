// What only an owner may do with the depot: bring content in, move a channel,
// and read what a change's person said (docs/contract.md, section 3). The home checks who asks; it is
// apart from the depot's client so that a page a change can rewrite need not
// hold it.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_link/kuri_link.dart';

/// What a person told their assistant, in their own words.
class Told {
  const Told(this.text, {this.isCut = false});
  final String text;

  /// Whether they said more than this.
  final bool isCut;
}

class OwnerDepot extends Depot {
  OwnerDepot(super.client);
  OwnerDepot.on(super.service) : super.on();

  /// Moves `channel` to `version`, only if it is still at `expect` (0 for
  /// a channel that does not exist yet): `channel_moved` otherwise. Returns
  /// where it was and its new position.
  Future<({String? previous, int seq})> setChannel(
    String kind,
    String name,
    String channel,
    String version, {
    required int expect,
  }) async {
    final r =
        await service.call('set_channel', {
              'kind': kind,
              'name': name,
              'channel': channel,
              'version': version,
              'expect': expect,
            })
            as Map;
    return (previous: r['previous'] as String?, seq: cborInt(r['seq']));
  }

  /// What the person a candidate was made for had told their assistant when
  /// it was handed in; null where the home never learned it. An owner's
  /// alone: it was said to the assistant, and to no one at home.
  Future<Told?> told(String kind, String name, String version) async {
    final r =
        await service.call('told', {
              'kind': kind,
              'name': name,
              'version': version,
            })
            as Map;
    final told = r['told'] as Map?;
    if (told == null) return null;
    return Told(told['text'] as String, isCut: told['cut'] == true);
  }

  /// Uploads one blob, `bytes`, whose digest is `digest`: whether the depot
  /// stored it now (false: it held it already). The depot checks the size
  /// and the digest, and keeps nothing of a blob that fails them.
  Future<bool> put(Digest digest, Uint8List bytes) async {
    final s = await service.open('put', {
      'digest': digest.toWire(),
      'size': bytes.length,
    });
    try {
      return await _put(s, bytes);
    } finally {
      s.dispose();
    }
  }

  static Future<bool> _put(LinkStream s, Uint8List bytes) async {
    Object? writeFailed;
    try {
      const chunk = 256 << 10;
      for (var at = 0; at < bytes.length; at += chunk) {
        final end = at + chunk < bytes.length ? at + chunk : bytes.length;
        await s.write(data: Uint8List.sublistView(bytes, at, end));
      }
      await s.finish();
    } catch (e) {
      // A blob the depot already holds is answered at once and the rest
      // is not read: its answer, not the failed write, is the outcome.
      writeFailed = e;
    }
    final reply = BytesBuilder(copy: false);
    while (true) {
      final Uint8List part;
      try {
        part = await s.read(max: 1 << 16);
      } catch (_) {
        if (writeFailed != null) throw writeFailed;
        rethrow;
      }
      if (part.isEmpty) break;
      reply.add(part);
    }
    if (reply.isEmpty) {
      throw writeFailed ?? const DepotFault('storage', 'no answer to put');
    }
    final r = cbor.decode(reply.takeBytes()).toObject() as Map;
    final error = r['error'];
    if (error is Map) {
      throw DepotFault(error['code'] as String, error['detail'] as String);
    }
    return r['stored'] as bool;
  }

  /// Publishes `manifest`, a map as the contract writes it (section 2):
  /// its digest, and whether it is new.
  Future<({Digest digest, bool created})> publish(
    Map<String, Object?> manifest,
  ) async {
    final r = await service.call('publish', {'manifest': manifest}) as Map;
    return (digest: Digest.of(r['digest']), created: r['created'] as bool);
  }
}

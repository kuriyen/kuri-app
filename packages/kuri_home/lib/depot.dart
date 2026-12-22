// The depot as the pages see it: the calls of app `pub` that they need
// (docs/contract.md, section 3), spoken in CBOR over Kuri Link.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:kuri_link/kuri_link.dart';

import 'home_app.dart';

export 'home_app.dart' show DepotFault;

/// Kuri Link's name for the depot's application (`kuri_pub::APP`).
const app = 'pub';

/// A blob or manifest's digest, `{alg, hex}`, read whatever its `alg`.
class Digest {
  const Digest(this.alg, this.hex);

  final String alg;
  final String hex;

  static Digest of(Object? v) {
    final m = v as Map;
    return Digest(m['alg'] as String, m['hex'] as String);
  }

  Map<String, String> toWire() => {'alg': alg, 'hex': hex};

  @override
  String toString() => '$alg:$hex';

  @override
  bool operator ==(Object other) =>
      other is Digest && other.alg == alg && other.hex == hex;

  @override
  int get hashCode => Object.hash(alg, hex);
}

class KindCount {
  const KindCount(this.kind, this.names);
  final String kind;
  final int names;
}

class NameEntry {
  const NameEntry(this.name, this.versions, this.channels);
  final String name;
  final int versions;

  /// Channel → the version it names.
  final Map<String, String> channels;
}

class VersionEntry {
  const VersionEntry(
    this.version,
    this.manifest,
    this.published, {
    this.heldFor,
  });
  final String version;
  final Digest manifest;
  final DateTime published;

  /// Whom it was made for, while it is a candidate, which only they and the
  /// owners may read (section 3.1); null for a version everyone may.
  final String? heldFor;
}

/// One page of a listing, and the cursor for the next one if there is more.
class Page<T> {
  const Page(this.items, this.next);
  final List<T> items;
  final String? next;
}

class FileEntry {
  const FileEntry(this.path, this.size, this.digest);
  final String path;
  final int size;

  /// Its blob's digest: what `get` is asked for, and what the bytes that
  /// come must hash to.
  final Digest digest;
}

class Dep {
  const Dep(this.kind, this.name, this.req);
  final String kind;
  final String name;
  final String req;
}

/// Where a version came from that is another one changed (section 2.1).
class PatchOrigin {
  const PatchOrigin(this.base, this.record);

  /// The manifest of the version changed.
  final Digest base;

  /// The blob that says what was asked for: [Depot.patchRecord] reads it.
  final Digest record;
}

/// What a patch record says to a person: section 2.1 has the rest of it.
class PatchRecord {
  const PatchRecord(this.asked, {this.agent, this.made});

  /// Everything that was asked for, in the person's words and in order.
  final List<String> asked;

  /// What wrote the change, where it says.
  final String? agent;
  final DateTime? made;

  static PatchRecord of(Object? v) {
    final m = v as Map;
    final made = cborIntOrNull(m['created']);
    return PatchRecord(
      (m['intent'] as List).cast<String>(),
      agent: m['agent'] as String?,
      made: made == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(made, isUtc: true),
    );
  }
}

/// One version, read.
class Manifest {
  const Manifest({
    required this.kind,
    required this.name,
    required this.version,
    required this.digest,
    required this.files,
    required this.deps,
    required this.meta,
    this.target,
    this.patch,
  });

  final String kind;
  final String name;
  final String version;
  final Digest digest;
  final List<FileEntry> files;
  final List<Dep> deps;
  final Map<String, String> meta;

  /// The platform its files are for, `{os, arch}`; null for any.
  final Map<String, String>? target;

  /// The version it changed and what for; null for one that is no change
  /// to another.
  final PatchOrigin? patch;

  /// A manifest with no files and some deps names others: delivering it
  /// delivers each (section 2, `files`).
  bool get isList => files.isEmpty && deps.isNotEmpty;
}

enum Layout { tree, flat }

class Delivered {
  const Delivered({
    required this.kind,
    required this.name,
    required this.version,
    required this.dir,
    required this.files,
    required this.copied,
    required this.bytes,
  });

  final String kind;
  final String name;
  final String version;

  /// Where its paths went, relative to the share.
  final String dir;
  final int files;

  /// How many files this delivery wrote; the rest were already there.
  final int copied;
  final int bytes;
}

/// A CBOR unsigned integer as decoded: an `int`, or a `BigInt` where the
/// decoder gives one, as it may on the web for a large value.
int cborInt(Object? v) => v is BigInt ? v.toInt() : v as int;

/// [cborInt], or null for an absent value.
int? cborIntOrNull(Object? v) => v == null ? null : cborInt(v);

/// The depot, opened through Kuri Link.
class Depot {
  Depot(this.client) : _app = HomeApp(client);

  final LinkClient client;
  final HomeApp _app;

  Future<List<KindCount>> kinds() async {
    final r = await _app.call('kinds') as List;
    return [
      for (final k in r.cast<Map>())
        KindCount(k['kind'] as String, cborInt(k['names'])),
    ];
  }

  Future<Page<NameEntry>> list(String kind, {String? after}) async {
    final r = await _app.call('list', {'kind': kind, 'after': after}) as Map;
    return Page([
      for (final i in (r['items'] as List).cast<Map>())
        NameEntry(i['name'] as String, cborInt(i['versions']), {
          for (final MapEntry(:key, :value) in (i['channels'] as Map).entries)
            key as String: (value as Map)['version'] as String,
        }),
    ], r['next'] as String?);
  }

  Future<Page<VersionEntry>> versions(
    String kind,
    String name, {
    String? after,
  }) async {
    final r =
        await _app.call('versions', {
              'kind': kind,
              'name': name,
              'after': after,
            })
            as Map;
    return Page([
      for (final i in (r['items'] as List).cast<Map>())
        VersionEntry(
          i['version'] as String,
          Digest.of(i['manifest']),
          DateTime.fromMillisecondsSinceEpoch(
            cborInt(i['published']),
            isUtc: true,
          ),
          heldFor: i['held_for'] as String?,
        ),
    ], r['next'] as String?);
  }

  Future<Manifest> manifest(String kind, String name, String version) async {
    final r =
        await _app.call('manifest', {
              'kind': kind,
              'name': name,
              'version': version,
            })
            as Map;
    final m = r['manifest'] as Map;
    return Manifest(
      kind: m['kind'] as String,
      name: m['name'] as String,
      version: m['version'] as String,
      digest: Digest.of(r['digest']),
      files: [
        for (final f in (m['files'] as List).cast<Map>())
          FileEntry(
            f['path'] as String,
            cborInt(f['size']),
            Digest.of(f['digest']),
          ),
      ],
      deps: [
        for (final d in ((m['deps'] ?? const []) as List).cast<Map>())
          Dep(d['kind'] as String, d['name'] as String, d['req'] as String),
      ],
      meta: {
        for (final MapEntry(:key, :value)
            in ((m['meta'] ?? const {}) as Map).entries)
          key as String: value as String,
      },
      target: switch (m['target']) {
        final Map t => {
          for (final MapEntry(:key, :value) in t.entries)
            key as String: value as String,
        },
        _ => null,
      },
      patch: switch (m['origin']) {
        {'type': 'patch', 'base': final Map base, 'patch': final Map record} =>
          PatchOrigin(Digest.of(base), Digest.of(record)),
        _ => null,
      },
    );
  }

  /// The most a patch record holds: a manifest's bound.
  static const maxRecord = 256 << 10;

  /// What a version that is a change to another was asked to change.
  Future<PatchRecord> patchRecord(PatchOrigin patch) async => PatchRecord.of(
    cbor.decode(await _blob(patch.record, maxRecord)).toObject(),
  );

  /// A blob of at most `most` bytes, whole. A stream cut short ends as a
  /// whole one does, so only its digest tells that all of it came.
  Future<Uint8List> _blob(Digest digest, int most) async {
    final s = await openGet(digest);
    final bytes = BytesBuilder(copy: false);
    try {
      while (true) {
        final part = await s.read(max: 1 << 16);
        if (part.isEmpty) break;
        bytes.add(part);
        if (bytes.length > most) {
          throw DepotFault('too_large', '$digest is over $most bytes');
        }
      }
    } finally {
      s.dispose();
    }
    final whole = bytes.takeBytes();
    if (digest.alg != 'sha256' || '${sha256.convert(whole)}' != digest.hex) {
      throw DepotFault('digest_mismatch', '$digest did not come whole');
    }
    return whole;
  }

  /// The version `channel` points at, and the channel's position; `null`
  /// if the channel does not exist yet.
  Future<({String version, int seq})?> onChannel(
    String kind,
    String name,
    String channel,
  ) async {
    try {
      final r =
          await _app.call('manifest', {
                'kind': kind,
                'name': name,
                'channel': channel,
              })
              as Map;
      return (version: r['version'] as String, seq: cborInt(r['seq']));
    } on DepotFault catch (f) {
      if (f.code == 'not_found') return null;
      rethrow;
    }
  }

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
        await _app.call('set_channel', {
              'kind': kind,
              'name': name,
              'channel': channel,
              'version': version,
              'expect': expect,
            })
            as Map;
    return (previous: r['previous'] as String?, seq: cborInt(r['seq']));
  }

  /// Which of `digests` the depot holds, in their order (at most 1024).
  Future<List<bool>> has(List<Digest> digests) async {
    final r =
        await _app.call('has', {
              'digests': [for (final d in digests) d.toWire()],
            })
            as List;
    return r.cast<bool>();
  }

  /// Uploads one blob, `bytes`, whose digest is `digest`: whether the depot
  /// stored it now (false: it held it already). The depot checks the size
  /// and the digest, and keeps nothing of a blob that fails them.
  Future<bool> put(Digest digest, Uint8List bytes) async {
    final s = await _app.open('put', {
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

  /// Opens `get` on the blob `digest`, from byte `offset` on: the stream
  /// carries its bytes to the end, then ends. A reply has no length, so a
  /// stream cut short ends as a whole one does: the caller compares what
  /// came with the size it knows, and asks again from where it stopped.
  Future<LinkStream> openGet(Digest digest, {int offset = 0}) => _app.open(
    'get',
    {'digest': digest.toWire(), if (offset > 0) 'offset': offset},
  );

  /// Publishes `manifest`, a map as the contract writes it (section 2):
  /// its digest, and whether it is new.
  Future<({Digest digest, bool created})> publish(
    Map<String, Object?> manifest,
  ) async {
    final r = await _app.call('publish', {'manifest': manifest}) as Map;
    return (digest: Digest.of(r['digest']), created: r['created'] as bool);
  }

  /// Copies the versions `manifests` name into the depot's share, and
  /// returns once every file is in place: for gigabytes, minutes.
  Future<List<Delivered>> deliver(List<Digest> manifests, Layout layout) async {
    final r =
        await _app.call('deliver', {
              'manifests': [for (final d in manifests) d.toWire()],
              'layout': layout.name,
            })
            as Map;
    return [
      for (final i in (r['items'] as List).cast<Map>())
        Delivered(
          kind: i['kind'] as String,
          name: i['name'] as String,
          version: i['version'] as String,
          dir: i['dir'] as String,
          files: cborInt(i['files']),
          copied: cborInt(i['copied']),
          bytes: cborInt(i['bytes']),
        ),
    ];
  }
}

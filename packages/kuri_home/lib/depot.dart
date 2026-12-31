// The depot as the pages see it: the calls of app `pub` that they need
// (docs/contract.md, section 3), spoken in CBOR over Kuri Link. What brings
// something into the depot, or moves a channel, is an owner's to do and not
// here: package:pub_shelf/owner_depot.dart.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:kuri_link/kuri_link.dart';

import 'home_app.dart';
import 'manifest.dart';

export 'home_app.dart' show DepotFault;
export 'manifest.dart';

/// Kuri Link's name for the depot's application (`kuri_pub::APP`).
const app = 'pub';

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

/// How full the depot is, in bytes.
class Space {
  const Space(this.blobs, {this.disk});

  /// What all that it keeps takes.
  final int blobs;

  /// The disk it is on, and what the depot can still write there; null where
  /// the disk does not say.
  final ({int total, int free})? disk;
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

/// The depot, opened through Kuri Link.
class Depot {
  Depot(LinkClient client) : this.on(HomeApp(client));
  Depot.on(this.service);

  /// The home's application the depot is.
  final HomeApp service;

  Future<List<KindCount>> kinds() async {
    final r = await service.call('kinds') as List;
    return [
      for (final k in r.cast<Map>())
        KindCount(k['kind'] as String, cborInt(k['names'])),
    ];
  }

  /// How full it is. The first answer after the home started may take a while:
  /// it counts what it keeps.
  Future<Space> space() async {
    final r = await service.call('space') as Map;
    return Space(
      cborInt(r['blobs']),
      disk: switch (r['disk']) {
        {'total': final total, 'free': final free} => (
          total: cborInt(total),
          free: cborInt(free),
        ),
        _ => null,
      },
    );
  }

  Future<Page<NameEntry>> list(String kind, {String? after}) async {
    final r = await service.call('list', {'kind': kind, 'after': after}) as Map;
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
        await service.call('versions', {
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
        await service.call('manifest', {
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
          await service.call('manifest', {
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

  /// Which of `digests` the depot holds, in their order (at most 1024).
  Future<List<bool>> has(List<Digest> digests) async {
    final r =
        await service.call('has', {
              'digests': [for (final d in digests) d.toWire()],
            })
            as List;
    return r.cast<bool>();
  }

  /// Opens `get` on the blob `digest`, from byte `offset` on: the stream
  /// carries its bytes to the end, then ends. A reply has no length, so a
  /// stream cut short ends as a whole one does: the caller compares what
  /// came with the size it knows, and asks again from where it stopped.
  Future<LinkStream> openGet(Digest digest, {int offset = 0}) => service.open(
    'get',
    {'digest': digest.toWire(), if (offset > 0) 'offset': offset},
  );

  /// Copies the versions `manifests` name into the depot's share, and
  /// returns once every file is in place: for gigabytes, minutes.
  Future<List<Delivered>> deliver(List<Digest> manifests, Layout layout) async {
    final r =
        await service.call('deliver', {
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

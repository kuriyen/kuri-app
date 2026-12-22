// What the depot's versions are made of (docs/contract.md, section 2),
// without the client that fetches them: the library's pages read these and
// never call the depot.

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

/// A CBOR unsigned integer as decoded: an `int`, or a `BigInt` where the
/// decoder gives one, as it may on the web for a large value.
int cborInt(Object? v) => v is BigInt ? v.toInt() : v as int;

/// [cborInt], or null for an absent value.
int? cborIntOrNull(Object? v) => v == null ? null : cborInt(v);

// One app of the home's, as an owner decides about it: the version every
// device uses, the changes that wait for a decision, and the other versions.
// Deciding is moving one channel, `stable`, and taking it back is moving it
// again (docs/builder.md, "Candidates and the decision").

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_home/depot.dart';
import 'package:pub_shelf/owner_depot.dart';

import 'words.dart';

/// What the home's devices follow.
const channel = 'stable';

/// Where a version came from: read when it is first looked for.
class Origin {
  const Origin({
    this.asked = const [],
    this.agent,
    this.made,
    this.from,
    this.told,
  });

  /// What it was asked for, as the assistant tells it; empty for a version
  /// that is no change to another.
  final List<String> asked;

  /// What the person of a candidate had told their assistant, as the record
  /// of the assistant's program has it; null where the home did not learn it.
  final Told? told;

  /// What wrote the change, where it says.
  final String? agent;
  final DateTime? made;

  /// The version it began with, whoever changed it on the way.
  final Beginning? from;
}

/// The version a change began with: of the candidates it was made through,
/// none counts, since keeping it keeps what they changed.
class Beginning {
  const Beginning(this.version, {required this.inUse});

  /// Null where the depot no longer lists it.
  final String? version;

  /// Whether it is the version in use, or was made through it. If not, what
  /// came into use since is not in the change, and keeping it undoes that.
  final bool inUse;
}

/// A move just made, which can be taken back.
class Moved {
  const Moved(this.to, {required this.from, required this.seq});
  final String to;
  final String from;

  /// Where the channel stood after it: taking it back is refused once
  /// anyone moved it again.
  final int seq;
}

class Versions extends ChangeNotifier {
  Versions(Depot depot, this.kind, this.name)
    : depot = OwnerDepot.on(depot.service);

  final OwnerDepot depot;
  final String kind;
  final String name;

  /// Every version the depot lists, the newest first.
  List<VersionEntry> all = const [];

  /// The version in use; null for an app no device follows yet.
  String? inUse;
  int _seq = 0;

  bool loaded = false;

  /// Why the versions could not be read, if they could not.
  String? trouble;

  /// What became of the last thing the person did here, if it failed.
  String? refused;

  /// The last move, while it can be taken back.
  Moved? moved;

  /// Whether a move is on its way.
  bool moving = false;

  final Map<String, Origin> _origins = {};
  final Set<String> _asking = {};

  /// Which candidates were opened from here, to be looked at.
  final Set<String> looked = {};

  /// Changes that wait for an owner's decision.
  List<VersionEntry> get waiting => [
    for (final v in all)
      if (v.heldFor != null) v,
  ];

  /// The rest, without the one in use.
  List<VersionEntry> get others => [
    for (final v in all)
      if (v.heldFor == null && v.version != inUse) v,
  ];

  VersionEntry? entry(String version) {
    for (final v in all) {
      if (v.version == version) return v;
    }
    return null;
  }

  /// Whether `version` was published before the one in use: choosing it
  /// goes back.
  bool isEarlier(String version) {
    int at(String? v) => all.indexWhere((e) => e.version == v);
    final now = at(inUse);
    return now >= 0 && at(version) > now;
  }

  /// Reads the versions again. The channel is read first: whatever it points
  /// at is then among the versions, and a move made in between is refused
  /// when this page makes its own.
  Future<void> load() async {
    try {
      final on = await depot.onChannel(kind, name, channel);
      final read = <VersionEntry>[];
      String? after;
      do {
        final page = await depot.versions(kind, name, after: after);
        read.addAll(page.items);
        after = page.next;
      } while (after != null);
      all = read.reversed.toList();
      inUse = on?.version;
      _seq = on?.seq ?? 0;
      loaded = true;
      trouble = null;
      if (moved case final m? when m.seq != _seq) moved = null;
      // Where a change began is told by the version in use.
      _origins.clear();
    } catch (e) {
      trouble = inWords(e);
    }
    _tell();
  }

  /// Where `version` came from, once it is read; asks for it the first time.
  Origin? origin(String version) {
    final known = _origins[version];
    if (known == null && _asking.add(version)) unawaited(_read(version));
    return known;
  }

  Future<void> _read(String version) async {
    final seq = _seq;
    final told = entry(version)?.heldFor == null ? null : _toldFor(version);
    Origin origin;
    try {
      origin = await _originOf(version, told);
    } catch (_) {
      // It is shown without: the version is still there to be chosen.
      origin = Origin(told: await told);
    }
    _asking.remove(version);
    // If another version came into use meanwhile, whoever shows this one
    // asks again.
    if (seq == _seq) _origins[version] = origin;
    _tell();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// What was asked for may arrive once nobody shows it any more.
  void _tell() {
    if (!_disposed) notifyListeners();
  }

  /// A home that cannot say it, as an older one, is one that does not know.
  Future<Told?> _toldFor(String version) async {
    try {
      return await depot.told(kind, name, version);
    } catch (_) {
      return null;
    }
  }

  Future<Origin> _originOf(String version, Future<Told?>? told) async {
    final m = await depot.manifest(kind, name, version);
    final patch = m.patch;
    if (patch == null) return const Origin();
    final record = await depot.patchRecord(patch);
    return Origin(
      asked: record.asked,
      agent: record.agent,
      made: record.made,
      from: await _beginning(patch),
      told: await told,
    );
  }

  /// Follows a change back to the version it began with. A candidate on the
  /// way is a change itself, made for the same person, and goes back
  /// further.
  Future<Beginning> _beginning(PatchOrigin patch) async {
    var from = patch;
    // As deep as versions stack before one is too long to be named.
    for (var deep = 0; deep < 32; deep++) {
      final base = all.where((v) => v.manifest == from.base).firstOrNull;
      if (base == null) return const Beginning(null, inUse: false);
      if (base.version == inUse) return Beginning(inUse, inUse: true);
      final next = base.heldFor == null
          ? null
          : (await depot.manifest(kind, name, base.version)).patch;
      if (next == null) return Beginning(base.version, inUse: false);
      from = next;
    }
    return const Beginning(null, inUse: false);
  }

  /// Makes `version` the one in use at home, if the one shown here still
  /// is.
  Future<void> use(String version) => _move(version, expect: _seq);

  /// Takes the last move back, unless someone moved it since.
  Future<void> takeBack() async {
    if (moved case final m?) await _move(m.from, expect: m.seq, back: true);
  }

  void wasLookedAt(String version) {
    if (looked.add(version)) _tell();
  }

  /// Puts away what was said of the last thing done.
  void dismiss() {
    moved = null;
    refused = null;
    _tell();
  }

  Future<void> _move(
    String version, {
    required int expect,
    bool back = false,
  }) async {
    if (moving) return;
    moving = true;
    refused = null;
    _tell();
    try {
      final (:previous, :seq) = await depot.setChannel(
        kind,
        name,
        channel,
        version,
        expect: expect,
      );
      moved = back || previous == null
          ? null
          : Moved(version, from: previous, seq: seq);
    } on DepotFault catch (e) {
      final since = e.code == 'channel_moved';
      if (since) moved = null;
      refused = since
          ? 'Someone chose another version meanwhile, so nothing was '
                'changed. This is how it is now.'
          : inWords(e);
    } catch (e) {
      // It may have arrived all the same: the versions, read again, say.
      refused = '${inWords(e)} Look which version is in use now.';
    }
    moving = false;
    await load();
  }
}

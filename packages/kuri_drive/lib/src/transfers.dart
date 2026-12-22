// Files on their way to the drive and from it.

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'drive.dart';
import 'files.dart';

enum Stage {
  /// For its turn, or for the person to say where to.
  waiting,
  going,

  /// Its name is taken: the person says what then.
  asking,
  done,
  failed,

  /// The person gave it up.
  stopped,
}

/// One file on its way.
sealed class Job {
  Job(this.place, this.path);

  final Place place;

  /// Where it is in the place, or will be.
  String path;
  String get name => nameOf(path);

  int get length;
  int moved = 0;
  Stage stage = Stage.waiting;

  /// Why it [Stage.failed].
  BackendError? why;

  bool get busy => stage == Stage.waiting || stage == Stage.going;
}

final class Sending extends Job {
  Sending(super.place, super.path, this.file);

  final PickedFile file;
  @override
  int get length => file.length;

  /// What has its name, while [Stage.asking]; null if that cannot be told,
  /// as for a name that differs only in large and small letters.
  Item? there;

  /// The tag of the file it takes the place of.
  String? _replaces;

  /// It is to have another name if its own is taken.
  bool _beside = false;
  Transfer? _transfer;
}

final class Fetching extends Job {
  Fetching(super.place, super.path, this.entry);

  final Item entry;
  @override
  int get length => entry.size;
  Fetch? _fetch;
}

/// What to do with a file whose name is taken.
enum Answer { replace, beside, skip }

class Transfers extends ChangeNotifier {
  Transfers(this._drive, {Future<void> Function(Duration)? pause})
    : _pause = pause ?? Future<void>.delayed;

  final Drive _drive;
  final Future<void> Function(Duration) _pause;

  /// How many files are sent at once: small ones wait for an answer more
  /// than for their bytes.
  static const _atOnce = 3;

  final jobs = <Job>[];
  bool _stopped = false;

  bool get busy => jobs.any((j) => j.busy);

  /// Something would be lost if this ended now.
  bool get loses => jobs.any((j) => j.busy || j.stage == Stage.asking);

  void _tell() {
    if (!_stopped) notifyListeners();
  }

  void send(Place place, String folder, List<PickedFile> files) {
    if (files.isEmpty) return;
    jobs.addAll([
      for (final f in files) Sending(place, within(folder, f.name), f),
    ]);
    _tell();
    _next();
  }

  void _next() {
    var going = jobs
        .whereType<Sending>()
        .where((j) => j.stage == Stage.going)
        .length;
    for (final job in jobs.whereType<Sending>().toList()) {
      if (going >= _atOnce) break;
      if (job.stage != Stage.waiting) continue;
      going++;
      unawaited(_send(job));
    }
    if (!busy) _finished();
  }

  Future<void> _send(Sending job) async {
    job
      ..stage = Stage.going
      ..moved = 0
      ..why = null
      ..there = null;
    _tell();
    try {
      final entry = await _put(job);
      job
        ..stage = Stage.done
        ..moved = job.length;
      _drive.has(job.place.id, folderOf(job.path), entry);
    } on BackendError catch (e) {
      if (job.stage == Stage.stopped) {
        // Whatever it failed of.
      } else if (e.code == 'conflict') {
        final there = await _drive.find(job.place.id, job.path);
        if (job.stage == Stage.going) {
          job
            ..there = there
            ..stage = Stage.asking;
        }
      } else {
        job
          ..why = e
          ..stage = Stage.failed;
      }
    }
    if (_stopped) return;
    _tell();
    _next();
  }

  /// Sends it; one that is to stand beside what has its name tries the names
  /// after it, which replaces nothing.
  Future<Item> _put(Sending job) async {
    final asked = job.path;
    for (var n = 2; ; n++) {
      final transfer = job._transfer = _drive.client.put(
        job.place.id,
        job.path,
        job.file,
        replace: job._replaces,
      );
      final told = transfer.progress.listen((moved) => _moved(job, moved));
      try {
        return DriveClient.kept(await transfer.done);
      } on BackendError catch (e) {
        if (e.code != 'conflict' || !job._beside || n > 100) rethrow;
        if (job.stage != Stage.going) rethrow;
        job
          ..path = within(folderOf(asked), numbered(nameOf(asked), n))
          ..moved = 0;
      } finally {
        unawaited(told.cancel());
      }
    }
  }

  /// Told of a file's bytes now and then, not for each few of them.
  void _moved(Job job, int moved) {
    if (moved - job.moved < job.length / 100 && moved < job.length) return;
    job.moved = moved;
    _tell();
  }

  void answer(Sending job, Answer answer) {
    if (job.stage != Stage.asking) return;
    switch (answer) {
      case Answer.replace:
        final there = job.there;
        if (there == null || there.dir) return;
        job
          .._replaces = there.tag
          ..stage = Stage.waiting;
      case Answer.beside:
        job
          .._beside = true
          .._replaces = null
          ..stage = Stage.waiting;
      case Answer.skip:
        jobs.remove(job);
    }
    _tell();
    _next();
  }

  /// Hands the person the file at [path], seen as [entry]. Called from what
  /// they pressed, since the browser may ask where to.
  Future<void> fetch(Place place, String path, Item entry) async {
    final going = jobs.whereType<Fetching>().any(
      (j) => j.busy && j.place.id == place.id && j.path == path,
    );
    if (going) return;
    final job = Fetching(place, path, entry);
    jobs.add(job);
    _tell();
    await _fetch(job);
  }

  Future<void> _fetch(Fetching job) async {
    final fetch = job._fetch = Fetch(
      _drive.client,
      job.place.id,
      job.path,
      job.entry,
      pause: _pause,
      told: (moved) {
        if (job.stage == Stage.waiting) {
          job.stage = Stage.going;
          _tell();
        }
        _moved(job, moved);
      },
    );
    job
      ..stage = Stage.waiting
      ..moved = 0
      ..why = null;
    _tell();
    try {
      final saved = await _drive.host.saveFile(
        job.name,
        mediaTypeOf(job.name),
        fetch.bytes,
        length: job.length,
      );
      // They changed their mind before it began: as if never asked.
      if (saved) {
        job
          ..stage = Stage.done
          ..moved = job.length;
      } else {
        jobs.remove(job);
      }
    } catch (e) {
      // One given up may end only later, when it was begun again.
      if (job._fetch != fetch) return;
      if (job.stage != Stage.stopped) {
        job
          ..stage = Stage.failed
          ..why = e is BackendError ? e : BackendError('device', message: '$e');
      }
    }
    if (_stopped) return;
    _tell();
    if (!busy) _finished();
  }

  void stopJob(Job job) {
    if (!job.busy) return;
    job.stage = Stage.stopped;
    switch (job) {
      case Sending():
        job._transfer?.cancel();
      case Fetching():
        job._fetch?.cancel();
    }
    _tell();
    _next();
  }

  /// Once more, from its start.
  void again(Job job) {
    if (job.stage != Stage.failed && job.stage != Stage.stopped) return;
    // To end the same way again is another end.
    _told = null;
    switch (job) {
      case Sending():
        job.stage = Stage.waiting;
        _tell();
        _next();
      case Fetching():
        unawaited(_fetch(job));
    }
  }

  /// Takes what is over off the list.
  void clear() {
    jobs.removeWhere((j) => !j.busy && j.stage != Stage.asking);
    _told = null;
    _tell();
  }

  /// Called with what became of them once none is on its way.
  void Function(List<Job> jobs)? finished;
  int? _told;

  void _finished() {
    // Each end is told of once.
    final over = Object.hashAll([for (final j in jobs) (j, j.stage)]);
    if (jobs.isEmpty || _told == over) return;
    _told = over;
    finished?.call(List.unmodifiable(jobs));
  }

  void stop() {
    _stopped = true;
    for (final job in jobs) {
      switch (job) {
        case Sending():
          job._transfer?.cancel();
        case Fetching():
          job._fetch?.cancel();
      }
    }
  }
}

/// One file as it comes, asked for again from where it was cut, and only as
/// long as it is the one that was seen.
class Fetch {
  Fetch(
    this._client,
    this._place,
    this._path,
    this._seen, {
    this.told,
    Future<void> Function(Duration)? pause,
  }) : _pause = pause ?? Future<void>.delayed;

  final DriveClient _client;
  final String _place;
  final String _path;
  final Item _seen;

  /// Told how many bytes came, 0 when it begins.
  final void Function(int moved)? told;
  final Future<void> Function(Duration) _pause;

  /// The waits before asking again while nothing more comes. After the last
  /// it is given up.
  static const _waits = [
    Duration(milliseconds: 500),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  bool _cancelled = false;
  Download? _now;

  void cancel() {
    _cancelled = true;
    _now?.cancel();
  }

  /// Its bytes, all of them, or an error.
  late final Stream<List<int>> bytes = _read();

  Stream<List<int>> _read() async* {
    var got = 0;
    var empty = 0;
    told?.call(0);
    while (true) {
      final from = got;
      BackendError? broke;
      try {
        _check();
        final file = _now = await _client.get(
          _place,
          _path,
          tag: _seen.tag,
          offset: got,
        );
        _check();
        await for (final part in file.bytes) {
          got += part.length;
          if (got > _seen.size) throw const BackendError('conflict');
          yield part;
          told?.call(got);
        }
      } on BackendError catch (e) {
        if (!e.offline && e.code != 'unknown') rethrow;
        broke = e;
      }
      // The drive keeps the last of a file back until it has seen that it did
      // not change on the way: whoever has every byte has the file.
      if (got == _seen.size && (got > 0 || broke == null)) return;
      if (got > from) {
        empty = 0;
        if (broke == null) continue;
      }
      if (empty == _waits.length) {
        throw broke ?? const BackendError('size_mismatch');
      }
      await _pause(_waits[empty++]);
    }
  }

  void _check() {
    if (!_cancelled) return;
    _now?.cancel();
    throw const BackendError('cancelled');
  }

  /// The whole of it, for a file small enough to be held.
  Future<Uint8List> whole() async {
    final all = BytesBuilder(copy: false);
    await for (final part in bytes) {
      all.add(part);
    }
    return all.takeBytes();
  }

  /// No more than [most] of its first bytes.
  Future<Uint8List> first(int most) async {
    final all = BytesBuilder(copy: false);
    await for (final part in bytes) {
      final room = most - all.length;
      all.add(part.length > room ? part.sublist(0, room) : part);
      if (all.length == most) break;
    }
    return all.takeBytes();
  }
}

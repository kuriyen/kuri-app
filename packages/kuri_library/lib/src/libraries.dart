// The part of `pub-library/1` that the home's owners have: who reads each
// library, what is kept from a minor, and the books that nobody has rated; and
// `add_library` of `pub-setup/1`, which makes a library of a folder.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'library_client.dart' show libraryContract;

const setupContract = 'pub-setup/1';

/// Who reads a library.
enum Readers {
  nobody,
  adults,
  everyone,

  /// Whom a newer library knows. It is shown and never sent back.
  other;

  static Readers _read(Object? said) =>
      values.asNameMap()[said! as String] ?? other;
}

/// One library, and who reads it.
@immutable
final class Shelving {
  const Shelving({required this.id, required this.name, required this.readers});

  /// Null for one that somebody is to read and that is not there any more.
  final int? id;
  final String name;
  final Readers readers;

  bool get gone => id == null;
}

/// An age rating a book may have. They go up by [rating].
typedef AgeRating = ({int rating, String title});

/// What the owners have said of the whole library.
@immutable
final class ReadingRules {
  const ReadingRules({
    required this.libraries,
    required this.minorRating,
    required this.minorUnrated,
    required this.ratings,
  });

  final List<Shelving> libraries;

  /// The highest rating a minor reads. Below all of [ratings], they read
  /// nothing that is rated.
  final int minorRating;

  /// Whether a minor is shown a book that has no rating.
  final bool minorUnrated;

  /// Every one there is, from the lowest.
  final List<AgeRating> ratings;

  Shelving? named(String name) =>
      libraries.where((l) => l.name == name).firstOrNull;
}

/// A series that nobody has rated.
@immutable
final class Unrated {
  const Unrated({required this.id, required this.name, required this.library});
  final int id;
  final String name;
  final int library;
}

/// A library on its way: what it is made of, and why that did not work the
/// last time.
@immutable
final class Making {
  const Making(this.name, this.folder, [this.trouble]);
  final String name;
  final String folder;

  /// Null while it is being made.
  final BackendError? trouble;
}

/// Whether nobody can say if what was asked for was done: no answer came, or
/// none that can be read, or the home itself does not know yet.
bool isLost(BackendError e) =>
    (e.offline && e.code != 'unavailable') ||
    const {'unanswered', 'unknown', 'bad_answer', 'broken'}.contains(e.code);

/// The libraries as an owner sees them, and what is said of them. Whatever goes
/// wrong is a [BackendError].
class Libraries extends ChangeNotifier {
  Libraries(this._backend);
  final Backend _backend;

  /// Null until it is known.
  ReadingRules? now;

  /// Why it could not be read the last time.
  BackendError? trouble;

  bool get reading => _reading != null;
  Future<void>? _reading;
  bool _gone = false;

  /// Counts the readings and the changes: what was changed here is newer than
  /// an answer that was on its way.
  int _turn = 0;

  /// Reads it, once for all who ask while the answer is on its way.
  Future<void> read() => _reading ??= _read().whenComplete(() {
    _reading = null;
    _tell();
  });

  Future<void> _read() async {
    final turn = ++_turn;
    try {
      final rules = await _ask(libraryContract, 'rules', _rules);
      if (turn != _turn) return;
      now = rules;
      trouble = null;
    } on BackendError catch (e) {
      if (turn == _turn) trouble = e;
    }
  }

  /// Reads it as it is from now on: an answer already on its way may be from
  /// before.
  Future<void> _readAfter() async {
    await _reading;
    await read();
  }

  void _tell() {
    if (!_gone) notifyListeners();
  }

  /// Says who reads the library [name].
  Future<void> open(String name, Readers readers) => _say({
    'libraries': [
      {'name': name, 'readers': readers.name},
    ],
    // One that is gone is not spoken of once nobody is to read it.
  }, (now) => (now.named(name)?.readers ?? Readers.nobody) == readers);

  Future<void> limit(int rating) =>
      _say({'minor_age_rating': rating}, (now) => now.minorRating == rating);

  Future<void> showUnrated(bool shown) =>
      _say({'minor_unrated': shown}, (now) => now.minorUnrated == shown);

  /// Changes what is said and nothing else. One whose answer was lost is done
  /// if [made] says so of how it is now.
  Future<void> _say(
    Map<String, Object?> args,
    bool Function(ReadingRules now) made,
  ) async {
    try {
      final rules = await _ask(libraryContract, 'set_rules', _rules, args);
      _turn++;
      now = rules;
      trouble = null;
      _tell();
    } on BackendError catch (e) {
      await _readAfter();
      final now = this.now;
      if (isLost(e) && trouble == null && now != null && made(now)) return;
      rethrow;
    }
  }

  // --- a library of a folder ---

  /// The one on its way, or that did not come to be.
  Making? making;

  /// Has the home make a library of [folder], its path on the machine that has
  /// the files. It may take a minute or two, and goes on whatever page is
  /// shown; how it went is in [making]. Answers whether it is there.
  Future<bool> make(String name, String folder) async {
    if (making case Making(trouble: null)) return false;
    final before = now;
    making = Making(name, folder);
    _tell();
    BackendError? why;
    try {
      await _ask(
        setupContract,
        'add_library',
        (a) => (a! as Map)['id'] as int,
        {'name': name, 'folder': folder},
      );
    } on BackendError catch (e) {
      why = e;
    }
    await _readAfter();
    // No other can have come by this name meanwhile but this one.
    if (why != null &&
        isLost(why) &&
        trouble == null &&
        before != null &&
        !_has(before, name) &&
        _has(now!, name)) {
      why = null;
    }
    making = why == null ? null : Making(name, folder, why);
    _tell();
    return why == null;
  }

  static bool _has(ReadingRules rules, String name) =>
      rules.libraries.any((l) => l.name == name && !l.gone);

  /// Says no more of one that did not come to be.
  void forgetMaking() {
    if (making?.trouble == null) return;
    making = null;
    _tell();
  }

  // --- the books nobody has rated ---

  static const _perPage = 50;

  /// The series that have no rating: [known], the first of them as they were
  /// last seen, and some after those; and whether there are more.
  ///
  /// One that is rated leaves them and the rest move up, so the page to ask for
  /// goes by how many are left. [doubtful] of the known may have left too.
  Future<(List<Unrated>, bool)> unrated(
    List<Unrated> known, {
    int doubtful = 0,
  }) async {
    final all = [...known];
    final seen = {for (final s in known) s.id};
    var page = (known.length - doubtful) ~/ _perPage + 1;
    while (true) {
      final (items, more) = await _ask(libraryContract, 'unrated', (answer) {
        final page = answer! as Map;
        return (
          [
            for (final s in (page['items'] as List).cast<Map>())
              Unrated(
                id: s['id'] as int,
                name: s['name'] as String,
                library: s['library'] as int,
              ),
          ],
          page['more'] as bool,
        );
      }, {'page': page++, 'per_page': _perPage});
      all.addAll(items.where((s) => seen.add(s.id)));
      if (all.length > known.length || !more) return (all, more);
    }
  }

  /// Gives a series its rating. Doing it again changes nothing.
  Future<void> rate(int series, int rating) => _ask(
    libraryContract,
    'rate',
    (_) {},
    {'series': series, 'rating': rating},
  );

  Future<T> _ask<T>(
    String contract,
    String method,
    T Function(Object? answer) read, [
    Map<String, Object?> args = const {},
  ]) async {
    final Object? answer;
    try {
      answer = await _backend.call(contract, method, args);
    } on BackendError {
      rethrow;
    } catch (e, at) {
      Error.throwWithStackTrace(
        BackendError('broken', message: '$method: $e'),
        at,
      );
    }
    try {
      return read(answer);
    } on TypeError {
      throw BackendError('bad_answer', message: 'to $method');
    }
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

ReadingRules _rules(Object? answer) {
  final r = answer! as Map;
  return ReadingRules(
    libraries: [
      for (final l in (r['libraries'] as List).cast<Map>())
        Shelving(
          id: l['id'] as int?,
          name: l['name'] as String,
          readers: Readers._read(l['readers']),
        ),
    ],
    minorRating: r['minor_age_rating'] as int,
    minorUnrated: r['minor_unrated'] as bool,
    ratings: [
      for (final a in (r['ratings'] as List).cast<Map>())
        (rating: a['rating'] as int, title: a['title'] as String),
    ],
  );
}

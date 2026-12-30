// The notes of the one here, kept as they change: which there are, and those
// that are at work.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'names.dart';
import 'paper.dart';

/// Whether the same may work if it is asked again.
bool mayPass(BackendError e) =>
    e.offline ||
    const {
      'storage',
      'unavailable',
      'rate_limited',
      'timeout',
    }.contains(e.code);

/// How long to wait before the [n]th try again, from 1.
Duration waitOf(int n) =>
    Duration(seconds: (1 << (n - 1).clamp(0, 5)).clamp(1, 30));

class Notes extends ChangeNotifier {
  Notes(
    Shell shell, {
    this.patience = const Duration(seconds: 4),
    this.pause = const Duration(milliseconds: 1500),
    this.rest = const Duration(milliseconds: 500),
    this.now = DateTime.now,
  }) : client = NoteClient(shell.backend),
       host = shell.host,
       names = Names(shell.who),
       _account = shell.who.me?.id {
    _here = shell.who.changes.listen(_named);
  }

  /// Whose this device's things are.
  String? _account;
  late final StreamSubscription<Dot?> _here;

  /// The shell knows by now who is here. It has heard so before this, and what
  /// is kept from here on is under their name.
  void _named(Dot? me) {
    if (_done || me == null || me.id == _account) return;
    _account = me.id;
    for (final paper in _papers.values) {
      paper.keptElsewhere();
    }
  }

  final NoteClient client;
  final Host host;
  final Names names;

  /// How long the service may take to say that it listens before the list is
  /// asked for all the same: that says what is wrong.
  final Duration patience;

  /// How long the person has to pause before what they write is sent: the
  /// service keeps all of a text each time.
  final Duration pause;

  /// How long what is written has to rest before the device keeps it.
  final Duration rest;

  /// The time, which a test sets.
  final DateTime Function() now;

  StreamSubscription<NoteNews>? _following;
  Timer? _late;
  Timer? _again;
  int _tries = 0;
  bool _done = false;

  /// Whether the list was read.
  bool get loaded => _loaded;
  bool _loaded = false;

  /// Why the list could not be read, or is not kept up any more.
  BackendError? get trouble => _stopped ?? _trouble;
  BackendError? _trouble;

  /// Why following ended, once it did for good.
  BackendError? _stopped;

  /// The last changed first.
  List<Brief> get all => _all;
  List<Brief> _all = const [];

  /// Where the list goes on, and how much of it was asked for.
  String? _next;
  int _pages = 1;
  bool get hasMore => _next != null;

  // Following.

  /// Begins to follow, or begins again after it ended.
  void start() {
    if (_done) return;
    unawaited(_following?.cancel());
    _anew?.cancel();
    _stopped = null;
    _following = client.follow().listen(_heard, onError: _ended);
    _late?.cancel();
    _late = Timer(patience, () {
      if (!_loaded) unawaited(refresh());
    });
    notifyListeners();
  }

  /// The person looks here, or looks here again.
  void look() {
    if (_following == null) return start();
    _papers[_open]?.look();
  }

  void _heard(NoteNews news) {
    if (news is! Ready) _over = 0;
    switch (news) {
      case Ready():
        _late?.cancel();
        // What was told of while nobody listened is not known.
        unawaited(_meet());
        unawaited(refresh());
        _spoil();
      case Changed(:final notes, :final list):
        unawaited(refresh());
        _spoil(list ? null : notes);
    }
  }

  /// [notes], or all, may not be as they were.
  void _spoil([Set<String>? notes]) {
    for (final paper in _papers.values) {
      if (notes != null && !notes.contains(paper.id)) continue;
      if (paper.id == _open) {
        unawaited(paper.read());
      } else {
        paper.spoil();
      }
    }
  }

  /// How often in a row it ended with no more heard than that it began.
  int _over = 0;
  Timer? _anew;

  void _ended(Object e) {
    if (e is! BackendError) throw e;
    unawaited(_following?.cancel());
    _following = null;
    if (e.code == 'resume_expired') {
      // At once, but not round and round.
      if (_over++ == 0) return start();
      _anew = Timer(waitOf(_over - 1), start);
      return;
    }
    _stopped = e;
    notifyListeners();
  }

  Timer? _meets;
  int _missed = 0;
  int _meetings = 0;

  /// Asks who is here, and whom they may share with.
  Future<void> _meet() async {
    if (_done) return;
    final mine = ++_meetings;
    _meets?.cancel();
    try {
      final people = await client.people();
      if (_done || mine != _meetings) return;
      _missed = 0;
      names.know(people);
    } on BackendError catch (e) {
      // What is wrong the list says.
      if (_done || mine != _meetings || !mayPass(e)) return;
      _meets = Timer(e.retryAfter ?? waitOf(++_missed), _meet);
    }
  }

  // The list.

  bool _stale = false;
  bool _reading = false;

  /// Reads the list again, as far as it was read.
  Future<void> refresh() async {
    _stale = true;
    if (_reading || _done) return;
    _reading = true;
    _again?.cancel();
    try {
      while (_stale && !_done) {
        _stale = false;
        final all = <String, Brief>{};
        String? next;
        for (var page = 0; page < _pages; page++) {
          final read = await client.list(after: next);
          if (_done) return;
          // One that was changed meanwhile may come twice.
          for (final note in read.notes) {
            all.putIfAbsent(note.id, () => note);
          }
          next = read.next;
          if (next == null) break;
        }
        _all = [...all.values];
        _next = next;
        _loaded = true;
        _trouble = null;
        _tries = 0;
        notifyListeners();
      }
    } on BackendError catch (e) {
      if (_done) return;
      _trouble = e;
      if (mayPass(e)) _again = Timer(e.retryAfter ?? waitOf(++_tries), refresh);
      notifyListeners();
    } finally {
      _reading = false;
    }
  }

  /// Reads the next of the list, too.
  Future<void> more() async {
    if (_next == null || _reading) return;
    _pages++;
    await refresh();
  }

  /// Asks for all of it again, as the person wants.
  Future<void> again() async {
    if (_stopped != null) return start();
    _tries = _missed = 0;
    _papers[_open]?.look();
    unawaited(_meet());
    await refresh();
  }

  // Those at work.

  final _papers = <String, Paper>{};
  String? _open;

  /// How many are kept that are not looked at.
  static const _most = 12;

  /// The note that is looked at from now on; what was written on the one
  /// before is sent.
  Paper? open(String? id) {
    if (id != _open) {
      _papers[_open]?.flushAll();
      _open = id;
    }
    if (id == null || _done) return null;
    final there = _papers.remove(id);
    final paper = _papers[id] = there ?? Paper(this, id);
    there?.look();
    final idle = [
      for (final other in _papers.values)
        if (other != paper && !other.unsaved) other,
    ];
    for (final other in idle.take((_papers.length - _most).clamp(0, 99))) {
      (_papers.remove(other.id)!..removeListener(_told)).stop();
    }
    if (there == null) paper.addListener(_told);
    return paper;
  }

  /// Whether something is on its way is seen beside the list.
  void _told() {
    if (!_done) notifyListeners();
  }

  /// Whether what was written in [note] is not at the home.
  bool isUnsaved(String note) => _papers[note]?.unsaved ?? false;

  bool get unsaved => _papers.values.any((paper) => paper.unsaved);

  /// What was asked for and not answered: the same again is made once.
  final _making = <String, String>{};

  /// Makes a note of [text], or a list without one, and answers with its id.
  Future<String> make({String title = '', String? text}) async {
    final what = '$title\n$text';
    final id = _making[what] ??= newId();
    final NoteView? made;
    try {
      made = await client.make(title, id: id, text: text);
    } on BackendError catch (e) {
      if (!mayPass(e)) _making.remove(what);
      rethrow;
    }
    _making.remove(what);
    unawaited(refresh());
    if (made == null) throw const BackendError('not_found');
    return made.id;
  }

  /// Sends what is written, and waits a while until it is there.
  Future<bool> settle({Duration patience = const Duration(seconds: 5)}) async {
    for (final paper in _papers.values) {
      paper
        ..flushAll()
        ..nudge();
    }
    const step = Duration(milliseconds: 50);
    for (
      var left = patience;
      left > Duration.zero && _papers.values.any((paper) => paper.sending);
      left -= step
    ) {
      await Future<void>.delayed(step);
    }
    return !unsaved;
  }

  void stop() {
    if (_done) return;
    _done = true;
    _late?.cancel();
    _again?.cancel();
    _anew?.cancel();
    _meets?.cancel();
    for (final paper in _papers.values) {
      paper.stop();
    }
    unawaited(_following?.cancel());
    unawaited(_here.cancel());
    names.dispose();
    dispose();
  }
}

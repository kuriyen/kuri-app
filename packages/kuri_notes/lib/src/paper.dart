// One note at work: as the service last said it, with what the person changed
// since on top of it, and what they are writing.
//
// What is done to a note goes one after another, and each is sent under the
// same id until it is answered. Words that are not at the home yet are kept on
// the device too, and are let go of only when the person says so.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'notes.dart';

/// What is written there, and has not been sent.
class Draft {
  Draft(this.text, Iterable<String> of) : of = {...of};

  String text;

  /// The versions that these words go on from: of the ones that were there
  /// before, and of each that was on its way since and may have come.
  Set<String> of;

  /// Those are not the last any more: someone changed them meanwhile. Nothing
  /// is sent until the person has said which words are to stay.
  bool parted = false;

  /// Why the service does not take it as it is.
  BackendError? refused;

  Timer? _pause;

  /// It is sent in a moment.
  bool get _due => _pause?.isActive ?? false;
}

/// A change that is not answered yet.
class _Doing {
  _Doing(this.change, this.time, {Iterable<String> of = const []})
    : of = {...of};

  final Change change;
  final DateTime time;

  /// As a [Draft]'s, where it is words that are changed.
  final Set<String> of;

  /// Where words are changed by it, and what to.
  String? get at => switch (change.method) {
    'title' => Paper.title,
    'write' => Paper.text,
    'reword' => Paper.item(change.args['item']! as String),
    _ => null,
  };
  String get text =>
      change.args[at == Paper.title ? 'title' : 'text']! as String;

  /// The items that it takes off the list.
  Set<String> get removes =>
      change.method == 'remove' ? change.items : const {};
}

class Paper extends ChangeNotifier {
  Paper(this._notes, this.id) {
    unawaited(_begin());
  }

  final Notes _notes;
  final String id;

  // Where words are, by which drafts are kept.

  static const title = 'title';
  static const text = 'text';
  static String item(String id) => 'i/$id';

  /// As the service last said it.
  NoteView? _said;

  /// As it is once all that the person did is done.
  NoteView? get view => _view ??= switch (_said) {
    final said? => _doing.fold<NoteView>(said, _after),
    null => null,
  };
  NoteView? _view;

  /// [note] once [what] is done to it.
  NoteView _after(NoteView note, _Doing what) {
    final change = what.change;
    NoteView items(List<Item> Function(List<Item> all) then) =>
        switch (note.body) {
          ListBody(:final items) => note.copy(body: ListBody(then([...items]))),
          _ => note,
        };
    switch (change.method) {
      case 'title':
        return note.copy(title: what.text);
      case 'write':
        return note.copy(body: TextBody(what.text, change.id));
      case 'reword':
        return items(
          (all) => [
            for (final item in all)
              item.id == change.args['item']
                  ? Item(item.id, what.text, change.id, done: item.done)
                  : item,
          ],
        );
      case 'add':
        return items((all) {
          final there = {for (final item in all) item.id};
          return all..insertAll(change.to.among(all), [
            for (final (:id, :text) in change.added)
              if (!there.contains(id)) Item(id, text, change.id),
          ]);
        });
      case 'move':
        return items((all) {
          final at = all.indexWhere((item) => item.id == change.args['item']);
          if (at < 0) return all;
          final item = all.removeAt(at);
          return all..insert(change.to.among(all), item);
        });
      case 'tick':
        final done = change.args['done']! as bool;
        final by = (by: _notes.names.me?.id ?? '', at: what.time);
        return items(
          (all) => [
            for (final item in all)
              change.items.contains(item.id) && (item.done != null) != done
                  ? item.ticked(done ? by : null)
                  : item,
          ],
        );
      case 'remove':
        return items(
          (all) => [
            for (final item in all)
              if (!change.items.contains(item.id)) item,
          ],
        );
    }
    return note;
  }

  /// It is no more, or not the one here's to see.
  bool get gone => _gone;
  bool _gone = false;

  /// Why it could not be read.
  BackendError? get trouble => _trouble;
  BackendError? _trouble;

  /// Why what was done to it is not at the home yet.
  BackendError? get stuck => _stuck;
  BackendError? _stuck;

  /// Why the last thing that the person did was not done, for the page to say
  /// once.
  void Function(BackendError why)? onRefused;

  bool _over = false;

  void _moved() {
    if (_over) return;
    _view = null;
    notifyListeners();
  }

  // Reading it.

  bool _stale = false;
  bool _reading = false;
  int _tries = 0;
  Timer? _again;

  /// How many answers came. One that was asked for before another came may be
  /// older than that.
  int _answers = 0;

  /// Nothing is read, and nothing kept, before it is known what this device
  /// keeps already.
  Future<void> _begin() async {
    _begun = false;
    final turn = ++_turn;
    final [first, beside] = await Future.wait([
      for (final key in [_first, _beside]) _notes.host.kept(key),
    ]).onError((_, _) => [null, null]);
    if (_over || turn != _turn) return;
    if (idle) {
      _key = first == null && beside != null ? _beside : _first;
      _load(first ?? beside);
      if (_gone && !idle) {
        // It may be there again: that is asked before these are given up.
        _gone = false;
        _said = null;
      }
    } else {
      _key = first == null ? _first : _beside;
      _keepSoon();
    }
    _begun = true;
    final old = _stale || _spoilt || _reading || _trouble != null;
    if (_said != null && !_gone && !old) {
      _compare();
      unawaited(_run());
    }
    _moved();
    await read();
  }

  bool _begun = false;
  int _turn = 0;

  /// What this device keeps is under another name now, where there may be
  /// something from before. That is taken up if nothing is written here; what
  /// is, is kept beside it, and the other is there when the note is opened
  /// again.
  void keptElsewhere() {
    _resting?.cancel();
    _resting = null;
    unawaited(_begin());
  }

  /// Nothing was written here that is not at the home.
  bool get idle => _doing.isEmpty && _drafts.isEmpty && _adding.isEmpty;

  /// Reads it again, once more if something moves meanwhile.
  Future<void> read() async {
    _stale = true;
    if (_reading || _over || !_begun) return;
    _reading = true;
    _again?.cancel();
    try {
      while (_stale && !_over) {
        _stale = false;
        final before = _answers;
        try {
          final now = await _notes.client.get(id);
          if (_over) return;
          if (_answers++ != before) {
            _stale = true;
            continue;
          }
          _trouble = null;
          _tries = 0;
          _put(now);
        } on BackendError catch (e) {
          if (_over) return;
          if (e.code == 'not_found' || e.code == 'bad_id') {
            _left();
          } else {
            _trouble = e;
            if (mayPass(e)) {
              _again = Timer(e.retryAfter ?? waitOf(++_tries), read);
            }
          }
        }
      }
    } finally {
      _reading = false;
    }
    _moved();
  }

  /// It may not be as it was; read when it is next looked at.
  void spoil() => _spoilt = true;
  bool _spoilt = false;

  /// The person looks at it.
  void look() {
    if (_spoilt || _trouble != null) {
      _spoilt = false;
      unawaited(read());
    }
    nudge();
  }

  /// Nothing can be done to it any more. Of what was still to be done the
  /// words are left, for the person to say what becomes of them.
  void _left() {
    _gone = true;
    _trouble = null;
    final (:words, :late) = _pending();
    for (final draft in _drafts.values) {
      draft._pause?.cancel();
    }
    _drafts
      ..clear()
      ..addAll({
        for (final MapEntry(key: at, value: (:text, :of)) in words.entries)
          if (at != title && text.trim().isNotEmpty) at: Draft(text, of),
      });
    _giveBack([
      for (final (:id, :text) in late)
        if (!words.containsKey(item(id))) text,
    ]);
    if (_adding.trim().isEmpty) _adding = '';
    _dropAll();
    _keepSoon();
  }

  /// Does nothing more of what was to be done.
  void _dropAll() {
    _doing.clear();
    _stuck = null;
    _view = null;
    nudge();
  }

  void _put(NoteView? now) {
    if (now == null) return _left();
    _gone = false;
    _said = now;
    _view = null;
    _compare();
    // What was kept from before the page went is not on its way yet.
    unawaited(_run());
    _moved();
  }

  // Doing something to it.

  final _doing = <_Doing>[];
  bool _running = false;
  Completer<void>? _waiting;

  void _do(Change change, {Iterable<String> of = const []}) {
    _doing.add(_Doing(change, _notes.now(), of: of));
    _view = null;
    _keepSoon();
    unawaited(_run());
    _moved();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    var tries = 0;
    while (_doing.isNotEmpty && !_over) {
      final next = _doing.first;
      final before = _answers;
      NoteView? now;
      BackendError? why;
      try {
        now = await _notes.client.change(id, next.change);
      } on BackendError catch (e) {
        if (_over) return;
        if (mayPass(e)) {
          if (!_doing.contains(next)) continue;
          _stuck = e;
          _moved();
          await _wait(e.retryAfter ?? waitOf(++tries));
          continue;
        }
        why = e;
      }
      if (_over) return;
      tries = 0;
      if (!_doing.remove(next)) {
        // The note went meanwhile, or the person wants none of it.
        unawaited(read());
        continue;
      }
      _stuck = null;
      _view = null;
      final overlapped = _answers++ != before || _reading;
      if (why == null) {
        _put(now);
        if (overlapped) unawaited(read());
      } else {
        _refused(next, why);
        unawaited(read());
      }
      _keepSoon();
      _moved();
    }
    _running = false;
  }

  Future<void> _wait(Duration time) async {
    final waiting = _waiting = Completer<void>();
    final timer = Timer(time, () {
      if (!waiting.isCompleted) waiting.complete();
    });
    await waiting.future;
    timer.cancel();
    _waiting = null;
  }

  /// Tries at once what waits to be tried again.
  void nudge() {
    if (_waiting case final waiting? when !waiting.isCompleted) {
      waiting.complete();
    }
  }

  /// What was not done leaves its words behind, but for those of an item that
  /// the person took off the list since.
  void _refused(_Doing what, BackendError why) {
    if (what.change.args['item'] case final String id) {
      if (_takenOff(id)) return;
    }
    if (what.at case final at?) {
      // It may be written on by now, on top of words that never came to be:
      // the last say it all.
      final since = [
        for (final d in _doing)
          if (d.at == at) d,
      ];
      _doing.removeWhere(since.contains);
      final draft = _drafts[at] ??= Draft(
        (since.lastOrNull ?? what).text,
        const [],
      );
      draft.of.addAll(what.of);
      draft._pause?.cancel();
      if (at != title && (why.code == 'changed' || why.code == 'not_found')) {
        draft.parted = true;
      } else if (draft.text == what.text) {
        draft.refused = why;
      } else {
        _soon(at, draft);
      }
      // That is said where the words are.
      return;
    }
    if (what.change.method == 'add') {
      final texts = <String>[];
      for (final (:id, :text) in what.change.added) {
        final at = item(id);
        if (_takenOff(id)) continue;
        final since = [
          for (final d in _doing)
            if (d.change.args['item'] == id) d,
        ];
        _doing.removeWhere(since.contains);
        final last = since.where((d) => d.at == at).lastOrNull;
        texts.add(_drafts[at]?.text ?? last?.text ?? text);
        _forget(at);
      }
      if (texts.isEmpty) return;
      _giveBack(texts);
    }
    onRefused?.call(why);
  }

  /// Whether the person takes the item off the list afterwards. Then nothing
  /// else has to be done to it before.
  bool _takenOff(String id) {
    final off = _doing.indexWhere((d) => d.removes.contains(id));
    if (off < 0) return false;
    final before = {
      for (final d in _doing.take(off))
        if (d.change.args['item'] == id) d,
    };
    _doing.removeWhere(before.contains);
    return true;
  }

  /// Puts what items were to say where new ones are written.
  void _giveBack(List<String> texts) {
    final words = texts.where((text) => text.trim().isNotEmpty);
    if (words.isEmpty) return;
    adding = [...words, if (adding.isNotEmpty) adding].join('\n');
  }

  /// Asks for something that the person waits for: whom to share it with, or
  /// that it goes. The same again after no answer has the same id.
  Future<void> ask(Change change) async {
    final key = '${change.method} ${change.args['with'] ?? ''}';
    final same = _asked[key] ??= change;
    final before = _answers;
    final NoteView? now;
    try {
      now = await _notes.client.change(id, same);
    } on BackendError catch (e) {
      if (!mayPass(e)) {
        _asked.remove(key);
        if (e.code == 'not_found') unawaited(read());
      }
      rethrow;
    }
    // Afterwards it is another time, if it is asked again.
    _asked.clear();
    if (_over) return;
    final overlapped = _answers++ != before || _reading;
    _put(now);
    if (overlapped) unawaited(read());
    _moved();
  }

  final _asked = <String, Change>{};

  // The items of a list.

  List<Item> get items => switch (view?.body) {
    ListBody(:final items) => items,
    _ => const [],
  };

  void tick(Set<String> which, bool done) => _do(Change.tick(which, done));

  /// Puts items of these [texts] there, and answers with their ids.
  List<String> add(List<String> texts, To to) {
    final items = [for (final text in texts) (id: newId(), text: text)];
    _do(Change.add(items, to));
    return [for (final item in items) item.id];
  }

  void move(String which, To to) => _do(Change.move(which, to));

  /// Takes them off the list, and answers how they are put back.
  void Function() remove(Set<String> which) {
    final before = items;
    final of = {for (final item in before) item.id: _goesOn(item.version)};
    for (final id in which) {
      _forget(item(id));
    }
    _do(Change.remove(which));
    return () {
      To to = To.first;
      final done = <String>{};
      for (final item in before) {
        if (which.contains(item.id)) {
          _do(
            Change.add([(id: item.id, text: item.text)], to),
            of: of[item.id]!,
          );
          if (item.done != null) done.add(item.id);
        }
        to = To.after(item.id);
      }
      if (done.isNotEmpty) tick(done, true);
    };
  }

  // Its words.

  final _drafts = <String, Draft>{};

  /// What is written on the line for new items.
  String get adding => _adding;
  String _adding = '';
  set adding(String text) {
    if (text == _adding) return;
    _adding = text;
    _keepSoon();
    _moved();
  }

  /// The words that are there with their version; null where there are none
  /// any more. A title has no version: of two who change it, the later has it.
  ({String text, String version})? _at(String at) {
    final note = view;
    if (note == null) return null;
    if (at == title) return (text: note.title, version: '');
    return switch (note.body) {
      TextBody(:final text, :final version) when at == Paper.text => (
        text: text,
        version: version,
      ),
      final ListBody list => switch (list[at.substring(2)]) {
        final item? => (text: item.text, version: item.version),
        null => null,
      },
      _ => null,
    };
  }

  Draft? draft(String at) => _drafts[at];

  /// What is to be seen there: what the person writes, or else what it says.
  String wordsAt(String at) => _drafts[at]?.text ?? _at(at)?.text ?? '';

  /// What it says for the others, where the person writes something else.
  String theirs(String at) => _at(at)?.text ?? '';

  /// Items that the person was writing in when someone took them off.
  List<({String id, String text})> get orphans => [
    if (view != null)
      for (final MapEntry(:key, :value) in _drafts.entries)
        if (key.startsWith('i/') &&
            _at(key) == null &&
            value.text.trim().isNotEmpty &&
            !_doing.any((d) => d.at == key))
          (id: key.substring(2), text: value.text),
  ];

  /// What words go on from that are written where [version] is seen: that one,
  /// and if it is not known to have come, those before it.
  Set<String> _goesOn(String version) => {
    version,
    for (final d in _doing)
      if (d.change.id == version) ...d.of,
  };

  void write(String at, String text) {
    final there = _at(at);
    var draft = _drafts[at];
    if (draft == null) {
      if (there == null || there.text == text) return;
      draft = _drafts[at] = Draft(text, _goesOn(there.version));
    }
    draft
      ..text = text
      ..refused = null;
    if (!draft.parted && there?.text == text) {
      _forget(at);
    } else {
      _soon(at, draft);
    }
    _keepSoon();
    _moved();
  }

  /// Sends it once the person has paused.
  void _soon(String at, Draft draft) {
    draft._pause?.cancel();
    if (draft.parted) return;
    draft._pause = Timer(_notes.pause, () => flush(at));
  }

  void _forget(String at) {
    _drafts.remove(at)?._pause?.cancel();
    _keepSoon();
  }

  /// Sends what is written there.
  void flush(String at) {
    final draft = _drafts[at];
    if (draft == null || draft.parted || draft.refused != null) return;
    if (_over || _gone) return;
    // Not before it is known what it says, and that these words go on from it.
    final seen = _at(at)?.version;
    if (seen == null || (at != title && !draft.of.contains(seen))) return;
    _forget(at);
    final text = draft.text;
    _do(switch (at) {
      Paper.title => Change.title(text),
      Paper.text => Change.write(text, seen: seen),
      _ => Change.reword(at.substring(2), text, seen: seen),
    }, of: draft.of);
  }

  void flushAll() => [..._drafts.keys].forEach(flush);

  /// Whether what is written was of the words that are there now.
  void _compare() {
    for (final MapEntry(key: at, value: draft) in _drafts.entries.toList()) {
      final there = _at(at);
      if (there == null) {
        // An item that is gone, and nothing is written on it. What is still on
        // its way there would come back without this.
        if (draft.text.trim().isEmpty && !_doing.any((d) => d.at == at)) {
          _forget(at);
        }
        continue;
      }
      if (there.text == draft.text) {
        _forget(at);
        continue;
      }
      draft.parted = at != title && !draft.of.contains(there.version);
      if (draft.parted) {
        draft._pause?.cancel();
      } else if (draft.refused == null && !draft._due) {
        _soon(at, draft);
      }
    }
  }

  /// The person's own words are to be there, and not the others'.
  void keepMine(String at) {
    final draft = _drafts[at], there = _at(at);
    if (draft == null || there == null) return;
    draft
      ..of = {there.version}
      ..parted = false;
    flush(at);
  }

  /// The others' are, and the person's own are let go of.
  void takeTheirs(String at) {
    _forget(at);
    _moved();
  }

  /// Puts an item on the list again that someone took off, as the person
  /// wrote it.
  void putBack(String which) {
    final draft = _drafts[item(which)];
    if (draft == null) return;
    _forget(item(which));
    _do(Change.add([(id: which, text: draft.text)], To.last));
  }

  /// All that the person wrote and nobody has, where the note is gone.
  String get orphaned => [
    for (final at in _drafts.keys)
      if (at != title) _drafts[at]!.text,
    if (_adding.isNotEmpty) _adding,
  ].join('\n');

  /// The person needs none of it any more.
  void letGo() {
    for (final draft in _drafts.values) {
      draft._pause?.cancel();
    }
    _drafts.clear();
    _adding = '';
    _dropAll();
    unawaited(_keep());
    _moved();
  }

  /// Something the person did is not at the home.
  bool get unsaved =>
      _doing.isNotEmpty || _drafts.isNotEmpty || (_gone && _adding.isNotEmpty);

  /// It is on its way there, or about to be.
  bool get sending =>
      !_gone &&
      (_doing.isNotEmpty ||
          _drafts.values.any((d) => !d.parted && d.refused == null));

  // What this device keeps.

  Timer? _resting;

  /// What the person wrote that is not known to be at the home: words, by where
  /// they are, and items for a list.
  ({Map<String, ({String text, Set<String> of})> words, List<New> late})
  _pending() {
    final words = <String, ({String text, Set<String> of})>{};
    void say(String at, String text, Iterable<String> of) =>
        words[at] = (text: text, of: {...?words[at]?.of, ...of});
    final late = <String, String>{};
    for (final d in _doing) {
      if (d.at case final at?) say(at, d.text, [...d.of, d.change.id]);
      if (d.change.method == 'add') {
        for (final (:id, :text) in d.change.added) {
          late[id] = text;
        }
      }
      for (final id in d.removes) {
        late.remove(id);
        words.remove(item(id));
      }
    }
    _drafts.forEach((at, draft) => say(at, draft.text, draft.of));
    return (
      words: words,
      late: [for (final e in late.entries) (id: e.key, text: e.value)],
    );
  }

  /// Where that is.
  late String _key = _first;
  late final _first = 'draft/$id', _beside = '$_first/beside';

  void _keepSoon() {
    if (_over) return;
    _resting?.cancel();
    _resting = Timer(_notes.rest, () => unawaited(_keep()));
  }

  Future<void> _keep() async {
    _resting?.cancel();
    _resting = null;
    if (!_begun) return;
    await _notes.host.keep(
      _key,
      idle
          ? null
          : jsonEncode({
              // Sent again under the same ids, what was done is done once.
              'doing': [
                for (final d in _doing)
                  {
                    'method': d.change.method,
                    'id': d.change.id,
                    'args': d.change.args,
                    'time': d.time.millisecondsSinceEpoch,
                    'of': [...d.of],
                  },
              ],
              'words': {
                for (final MapEntry(:key, :value) in _drafts.entries)
                  key: {
                    'text': value.text,
                    'of': [...value.of],
                  },
              },
              'adding': _adding,
            }),
    );
  }

  void _load(String? kept) {
    try {
      if (jsonDecode(kept ?? '') case {
        'doing': final List<Object?> doing,
        'words': final Map<Object?, Object?> words,
        'adding': final String adding,
      }) {
        _doing.addAll([
          for (final d in doing)
            if (d case {
              'method': final String method,
              'id': final String id,
              'args': final Map<String, Object?> args,
              'time': final int time,
              'of': final List<Object?> of,
            })
              if (Change.again(method, id, args) case final change?)
                _Doing(
                  change,
                  DateTime.fromMillisecondsSinceEpoch(time),
                  of: of.whereType<String>(),
                ),
        ]);
        for (final MapEntry(:key, :value) in words.entries) {
          if ((key, value) case (
            final String at,
            {'text': final String text, 'of': final List<Object?> of},
          )) {
            _drafts[at] = Draft(text, of.whereType<String>());
          }
        }
        _adding = adding;
        _view = null;
      }
    } catch (_) {
      // None, another version's, or cut short.
    }
  }

  void stop() {
    if (_over) return;
    if (!_begun && !idle) {
      _key = _beside;
      _begun = true;
      unawaited(_keep());
    }
    if (_resting != null) unawaited(_keep());
    _over = true;
    _again?.cancel();
    for (final draft in _drafts.values) {
      draft._pause?.cancel();
    }
    nudge();
    dispose();
  }
}

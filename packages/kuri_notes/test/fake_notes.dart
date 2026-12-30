// A home's notes, made up for the tests: the rules of kuri-dot's that the page
// leans on, for as many dots as there are, each with a backend of its own.

import 'dart:async';

import 'package:kuri_shell/kuri_shell.dart';

const people = {'ana': 'Ana', 'bo': 'Bo', 'cy': 'Cy'};

/// Ana's agent; and Cy, who is a minor, shares no note with an agent.
const helper = 'helper';
const minor = 'cy';

class FakeNotes {
  final notes = <String, FakeNote>{};
  final _at = <String, FakeNoteBackend>{};
  int _made = 0;

  /// Those whom the home has no longer.
  final left = <String>{};

  /// By the clock here, a minute later at each change.
  DateTime clock = DateTime(2026, 12, 24, 10);

  /// The most notes in one answer.
  int perPage = 200;

  FakeNoteBackend at(String dot) => _at[dot] ??= FakeNoteBackend._(this, dot);

  FakeNote text(
    String dot,
    String title,
    String text, {
    List<String> shared = const [],
  }) => _add(
    FakeNote('n${++_made}', dot, title, clock)
      ..text = text
      ..shared.addAll(shared),
  );

  FakeNote list(
    String dot,
    String title,
    List<String> items, {
    List<String> done = const [],
    List<String> shared = const [],
  }) => _add(
    FakeNote('n${++_made}', dot, title, clock)
      ..items = [
        for (final (n, text) in items.indexed)
          FakeItem('i${n + 1}', text, 'v0')
            ..done = done.contains(text) ? (by: dot, at: clock) : null,
      ]
      ..shared.addAll(shared),
  );

  FakeNote _add(FakeNote note) {
    notes[note.id] = note;
    moved(note, by: note.owner, list: true);
    return note;
  }

  /// [by] did something to [note].
  void moved(FakeNote note, {String? by, bool list = false}) {
    if (by != null) {
      clock = clock.add(const Duration(minutes: 1));
      note
        ..by = by
        ..at = clock;
    }
    tell(notes: [note.id], list: list);
  }

  void tell({List<String> notes = const [], bool list = true}) {
    for (final backend in _at.values) {
      backend._emit('changed', {'notes': notes, 'list': list});
    }
  }
}

class FakeNote {
  FakeNote(this.id, this.owner, this.title, this.at) : by = owner;

  final String id;
  final String owner;
  String title;
  String by;
  DateTime at;

  /// None of a list.
  String? text;
  String version = 'v0';
  List<FakeItem> items = [];
  final shared = <String>{};

  FakeItem item(String text) => items.firstWhere((item) => item.text == text);
}

class FakeItem {
  FakeItem(this.id, this.text, this.version);

  final String id;
  String text;
  String version;
  ({String by, DateTime at})? done;
}

class FakeNoteBackend implements Backend {
  FakeNoteBackend._(this._all, this.dot);

  final FakeNotes _all;
  final String dot;

  /// What was asked, in order.
  final asked = <(String method, Map<String, Object?> args)>[];

  /// Method → what refuses it, until it is taken away.
  final fails = <String, BackendError>{};

  /// Method → what refuses it once it was done: the answer is lost.
  final loses = <String, BackendError>{};

  /// Method → what its answer waits for.
  final holds = <String, Completer<void>>{};

  /// The requests that were done, by their ids.
  final _written = <Object?, String>{};

  bool ready = true;
  final _following = <StreamController<Event>>[];
  int get following => _following.length;
  int _told = 0;

  int count(String method) => asked.where((a) => a.$1 == method).length;
  Map<String, Object?> last(String method) =>
      asked.lastWhere((a) => a.$1 == method).$2;

  void _emit(String kind, Map<String, Object?> data) {
    for (final to in [..._following]) {
      to.add(Event(resume: '${++_told}', kind: kind, data: data));
    }
  }

  void end(String code) {
    for (final to in [..._following]) {
      to
        ..addError(BackendError(code))
        ..close();
    }
    _following.clear();
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    if ((contract, method) != ('note/1', 'note.follow')) {
      throw ArgumentError('$contract $method');
    }
    late final StreamController<Event> to;
    to = StreamController(
      onListen: () {
        if (!ready) return;
        _following.add(to);
        to.add(Event(resume: '$_told', kind: 'ready', data: const {}));
      },
      onCancel: () => _following.remove(to),
    );
    return to.stream;
  }

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    if (contract != 'note/1') throw const BackendError('undeclared');
    checkValue(args);
    final said = (args! as Map).cast<String, Object?>();
    asked.add((method, said));
    if (fails[method] case final e?) throw e;
    final answer = _answer(method.substring('note.'.length), said);
    await holds[method]?.future;
    if (loses[method] case final e?) throw e;
    checkValue(answer);
    return answer;
  }

  Never _no(String code) => throw BackendError(code);

  FakeNote _note(Object? id) {
    final note = _all.notes[id];
    return note != null && (note.owner == dot || note.shared.contains(dot))
        ? note
        : _no('not_found');
  }

  Map<String, Object?> _about(FakeNote note) => {
    'owner': note.owner,
    if (_all.left.contains(note.owner)) 'left': true,
    'shared': [
      for (final dot in note.shared)
        if (!_all.left.contains(dot)) {'dot': dot},
    ],
    'made': 0,
    'by': note.by,
    'at': note.at.millisecondsSinceEpoch,
  };

  Map<String, Object?> _view(FakeNote note) => {
    'id': note.id,
    'title': note.title,
    'what': note.text != null
        ? {'type': 'text', 'text': note.text, 'version': note.version}
        : {
            'type': 'list',
            'items': [
              for (final item in note.items)
                {
                  'id': item.id,
                  'text': item.text,
                  'version': item.version,
                  'done': item.done == null
                      ? null
                      : {
                          'by': item.done!.by,
                          'at': item.done!.at.millisecondsSinceEpoch,
                        },
                },
            ],
          },
    ..._about(note),
  };

  Map<String, Object?> _brief(FakeNote note) => {
    'id': note.id,
    'title': note.title,
    'what': note.text != null
        ? {'type': 'text', 'start': note.text}
        : {
            'type': 'list',
            'items': note.items.length,
            'done': note.items.where((item) => item.done != null).length,
            'first': [
              for (final item
                  in note.items.where((item) => item.done == null).take(5))
                item.text,
            ],
          },
    ..._about(note),
  };

  Object? _answer(String method, Map<String, Object?> said) {
    switch (method) {
      case 'people':
        Map<String, Object?> one(String id) => {
          'dot': id,
          'display': people[id],
        };
        return {
          'me': one(dot),
          'people': [
            for (final id in people.keys)
              if (id != dot && !_all.left.contains(id)) one(id),
          ],
          'agents': [
            {'dot': helper, 'display': 'Helper', 'for': 'ana'},
          ],
        };
      case 'list':
        final mine = [
          for (final note in _all.notes.values)
            if (note.owner == dot || note.shared.contains(dot)) note,
        ]..sort((a, b) => b.at.compareTo(a.at));
        final from = int.parse(said['after'] as String? ?? '0');
        final to = from + _all.perPage;
        return {
          'notes': [
            for (final note in mine.skip(from).take(_all.perPage)) _brief(note),
          ],
          'next': to < mine.length ? '$to' : null,
        };
      case 'get':
        return _view(_note(said['note']));
      case 'make':
        final id = said['id']! as String;
        if (!_all.notes.containsKey('made-$id')) {
          final what = said['what']! as Map;
          _all._add(
            FakeNote('made-$id', dot, said['title']! as String, _all.clock)
              ..text = what['text'] as String?
              ..version = id
              ..items = _new(what['items'] as List? ?? const [], id),
          );
        }
        return {'note': _view(_all.notes['made-$id']!)};
    }
    // Sent again, it was done; perhaps by one who has it no longer.
    if (_written[said['id']] case final before?) {
      if (before != '$method $said') _no('conflict');
    } else {
      final note = _note(said['note']);
      _write(note, method, said);
      _written[said['id']] = '$method $said';
      _all.moved(
        note,
        by: const {'share', 'unshare', 'delete'}.contains(method) ? null : dot,
        list: const {'share', 'unshare', 'delete'}.contains(method),
      );
    }
    final now = _all.notes[said['note']];
    return {
      'note': now == null || now.owner != dot && !now.shared.contains(dot)
          ? null
          : _view(now),
    };
  }

  List<FakeItem> _new(List<Object?> items, String version) => [
    for (final item in items.cast<Map<Object?, Object?>>())
      FakeItem(item['id']! as String, item['text']! as String, version),
  ];

  void _write(FakeNote note, String method, Map<String, Object?> said) {
    final owns = note.owner == dot;
    final id = said['id']! as String;
    FakeItem? item(Object? id) =>
        note.items.where((item) => item.id == id).firstOrNull;
    int place(Object? to) => switch (to! as Map) {
      {'type': 'first'} => 0,
      {'type': 'after', 'item': final String after} when item(after) != null =>
        note.items.indexOf(item(after)!) + 1,
      _ => note.items.length,
    };
    switch (method) {
      case 'title':
        note.title = said['title']! as String;
      case 'write':
        if (said['seen'] != note.version) _no('changed');
        note
          ..text = said['text']! as String
          ..version = id;
      case 'add':
        final items = _new(said['items']! as List, id);
        if (items.any((item_) => item(item_.id) != null)) _no('conflict');
        if (note.items.length + items.length > 500) _no('too_much');
        note.items.insertAll(place(said['to']), items);
      case 'reword':
        final its = item(said['item']) ?? _no('not_found');
        if (said['seen'] != its.version) _no('changed');
        its
          ..text = said['text']! as String
          ..version = id;
      case 'tick':
        for (final which in said['items']! as List) {
          final its = item(which);
          if (its == null || (its.done != null) == said['done']) continue;
          its.done = its.done == null ? (by: dot, at: _all.clock) : null;
        }
      case 'move':
        final its = item(said['item']) ?? _no('not_found');
        note.items.remove(its);
        note.items.insert(place(said['to']), its);
      case 'remove':
        note.items.removeWhere((i) => (said['items']! as List).contains(i.id));
      case 'share':
        final to = said['with']! as String;
        if (!owns) _no('not_allowed');
        final all = {note.owner, ...note.shared, to};
        if (all.contains(minor) && all.contains(helper)) _no('unreachable');
        note.shared.add(to);
      case 'unshare':
        if (!owns && said['with'] != dot) _no('not_allowed');
        note.shared.remove(said['with']);
      case 'delete':
        if (!owns) _no('not_allowed');
        _all.notes.remove(note.id);
      default:
        throw ArgumentError(method);
    }
  }

  @override
  Transfer upload(
    String contract,
    String method,
    Stream<List<int>> bytes, {
    required String name,
    required String type,
    required int length,
    Object? args,
  }) => throw UnimplementedError();

  @override
  Future<Download> download(String contract, String method, [Object? args]) =>
      throw UnimplementedError();
}

class FakeHousehold implements Who {
  FakeHousehold(this.id, {this.knows = true});

  final String id;

  /// Whether the shell knows who is here, as it does where there is a chat.
  final bool knows;

  @override
  Dot get me => knows
      ? Dot(id: id, name: people[id] ?? id)
      : const Dot(id: 'paired', name: '', standsIn: true);

  @override
  Stream<Dot?> get changes => Stream.value(me);

  @override
  bool may(String action, {String? on}) => true;

  @override
  Future<Map<String, Dot>> named(Iterable<String> ids) async => {
    for (final id in ids) id: Dot(id: id, name: 'Someone who left', gone: true),
  };

  @override
  Future<({List<Dot> dots, String? next, bool more})> reachable(
    String query, {
    String? cursor,
  }) => throw UnimplementedError('the notes say whom one may share with');
}

/// Who is here is known only once they [come].
class Later implements Who {
  final _all = FakeHousehold('ana');
  final _changes = StreamController<Dot?>.broadcast();
  bool _here = false;

  void come() {
    _here = true;
    _changes.add(me);
  }

  @override
  Dot? get me =>
      _here ? _all.me : const Dot(id: 'home', name: '', standsIn: true);

  @override
  Stream<Dot?> get changes => _changes.stream;

  @override
  dynamic noSuchMethod(Invocation asked) => switch (asked.memberName) {
    #named => _all.named(asked.positionalArguments.single as Iterable<String>),
    _ => super.noSuchMethod(asked),
  };
}

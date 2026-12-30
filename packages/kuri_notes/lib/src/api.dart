// The home's notes as their service tells of them: kuri-dot's contract
// (note/src/api.rs, note/src/entry.rs), its answers read into the types here,
// and its refusals as they come, each a BackendError.

import 'dart:math';

import 'package:kuri_shell/kuri_shell.dart';

/// The contract of the notes' service.
const noteContract = 'note/1';

/// The longest title and the longest item, in characters; the most items on
/// one list; and the most bytes of words in one note, its title aside.
const maxTitle = 200;
const maxItem = 500;
const maxItems = 500;
const maxWords = 256 * 1024;

typedef _Said = Map<Object?, Object?>;

BackendError _bad(String what) =>
    BackendError('bad_answer', message: 'notes said $what');

/// What `key` of `said` holds. A test and not a cast: the web drops casts.
T _need<T>(_Said said, String key) => switch (said[key]) {
  final T value => value,
  final other => throw _bad('$key as ${other.runtimeType}'),
};

/// One that is left out where it is empty.
T _or<T>(_Said said, String key, T none) =>
    said[key] == null ? none : _need(said, key);

_Said _map(Object? said) =>
    said is _Said ? said : throw _bad('${said.runtimeType} for a map');

String _text(Object? said) =>
    said is String ? said : throw _bad('${said.runtimeType} for a text');

List<T> _all<T>(_Said said, String key, T Function(Object? item) read) => [
  for (final item in _or<List<Object?>>(said, key, const [])) read(item),
];

DateTime _time(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

/// Whose a note is, and who has it.
final class About {
  const About({
    required this.owner,
    required this.by,
    required this.at,
    this.left = false,
    this.shared = const [],
  });

  factory About._read(_Said map) => About(
    owner: _need(map, 'owner'),
    by: _need(map, 'by'),
    at: _time(_need(map, 'at')),
    left: _or(map, 'left', false),
    shared: _all(map, 'shared', (one) => _need(_map(one), 'dot')),
  );

  final String owner;

  /// Who last changed what it says, and when.
  final String by;
  final DateTime at;

  /// The owner is gone: it is still there for those who have it, and nobody
  /// can share or delete it.
  final bool left;

  /// The dots it is shared with, who may change it as its owner may.
  final List<String> shared;
}

/// A note in short.
final class Brief {
  const Brief({
    required this.id,
    required this.title,
    required this.start,
    required this.about,
  });

  factory Brief._read(Object? said) {
    final map = _map(said);
    return Brief(
      id: _need(map, 'id'),
      title: _need(map, 'title'),
      start: Start._read(_map(map['what'])),
      about: About._read(map),
    );
  }

  final String id;
  final String title;
  final Start start;
  final About about;
}

/// How a note begins.
sealed class Start {
  const Start();

  factory Start._read(_Said map) => switch (map['type']) {
    'text' => TextStart(_need(map, 'start')),
    'list' => ListStart(
      items: _need(map, 'items'),
      done: _need(map, 'done'),
      first: _all(map, 'first', _text),
    ),
    _ => const OtherStart(),
  };
}

final class TextStart extends Start {
  const TextStart(this.text);
  final String text;
}

final class ListStart extends Start {
  const ListStart({
    required this.items,
    required this.done,
    required this.first,
  });

  /// How many items it has, and how many of them are done.
  final int items;
  final int done;

  /// The first that are still to do.
  final List<String> first;
}

/// Of a kind that this program does not know.
final class OtherStart extends Start {
  const OtherStart();
}

/// All of one note.
final class NoteView {
  const NoteView({
    required this.id,
    required this.title,
    required this.body,
    required this.about,
  });

  factory NoteView.read(Object? said) {
    final map = _map(said);
    return NoteView(
      id: _need(map, 'id'),
      title: _need(map, 'title'),
      body: Body._read(_map(map['what'])),
      about: About._read(map),
    );
  }

  final String id;
  final String title;
  final Body body;
  final About about;

  NoteView copy({String? title, Body? body, List<String>? shared}) => NoteView(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    about: shared == null
        ? about
        : About(
            owner: about.owner,
            by: about.by,
            at: about.at,
            left: about.left,
            shared: shared,
          ),
  );
}

/// What a note says.
sealed class Body {
  const Body();

  factory Body._read(_Said map) => switch (map['type']) {
    'text' => TextBody(_need(map, 'text'), _need(map, 'version')),
    'list' => ListBody(_all(map, 'items', Item._read)),
    _ => const OtherBody(),
  };
}

final class TextBody extends Body {
  const TextBody(this.text, this.version);
  final String text;

  /// To say with a change of it.
  final String version;
}

final class ListBody extends Body {
  const ListBody(this.items);
  final List<Item> items;

  Item? operator [](String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }
}

/// Of a kind that this program does not know.
final class OtherBody extends Body {
  const OtherBody();
}

final class Item {
  const Item(this.id, this.text, this.version, {this.done});

  factory Item._read(Object? said) {
    final map = _map(said);
    final done = map['done'] == null ? null : _map(map['done']);
    return Item(
      _need(map, 'id'),
      _need(map, 'text'),
      _need(map, 'version'),
      done: done == null
          ? null
          : (by: _need<String>(done, 'by'), at: _time(_need(done, 'at'))),
    );
  }

  final String id;
  final String text;

  /// To say with a change of its text.
  final String version;

  /// Who ticked it, and when; none if it is still to do.
  final Done? done;

  Item ticked(Done? done) => Item(id, text, version, done: done);
  Item worded(String text) => Item(id, text, version, done: done);
}

typedef Done = ({String by, DateTime at});

/// An item that is not on the list yet.
typedef New = ({String id, String text});

/// Where on a list: right after [item], or last if that is not on it any more.
sealed class To {
  const To();
  const factory To.after(String item) = After;
  static const To first = First();
  static const To last = Last();

  factory To._read(Object? written) => _whole(written) ?? last;

  static To? _whole(Object? written) => switch (written) {
    {'type': 'first'} => first,
    {'type': 'last'} => last,
    {'type': 'after', 'item': final String item} => After(item),
    _ => null,
  };

  Map<String, Object?> get written => switch (this) {
    First() => {'type': 'first'},
    Last() => {'type': 'last'},
    After(:final item) => {'type': 'after', 'item': item},
  };

  /// Where in [items] that is.
  int among(List<Item> items) => switch (this) {
    First() => 0,
    Last() => items.length,
    After(:final item) => switch (items.indexWhere((i) => i.id == item)) {
      -1 => items.length,
      final at => at + 1,
    },
  };
}

final class First extends To {
  const First();
}

final class Last extends To {
  const Last();
}

final class After extends To {
  const After(this.item);
  final String item;
}

/// Who is here, and whom they may share a note with.
typedef People = ({Dot me, List<Dot> others});

/// What someone who follows is told.
sealed class NoteNews {
  const NoteNews();
}

final class Ready extends NoteNews {
  const Ready();
}

/// These are not as they were, nor, with [list], is which notes there are.
final class Changed extends NoteNews {
  const Changed(this.notes, {this.list = false});
  final Set<String> notes;
  final bool list;
}

final _random = Random.secure();

/// A name for something that is sent, so that sent twice it is done once.
String newId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

/// A change to a note, which is the same however often it is sent.
final class Change {
  Change._(this.method, this.args) : id = newId();

  Change.title(String title) : this._('title', {'title': title});
  Change.write(String text, {required String seen})
    : this._('write', {'seen': seen, 'text': text});
  Change.add(List<New> items, To to)
    : this._('add', {
        'items': [
          for (final item in items) {'id': item.id, 'text': item.text},
        ],
        'to': to.written,
      });
  Change.reword(String item, String text, {required String seen})
    : this._('reword', {'item': item, 'seen': seen, 'text': text});
  Change.tick(Set<String> items, bool done)
    : this._('tick', {
        'items': [...items],
        'done': done,
      });
  Change.move(String item, To to)
    : this._('move', {'item': item, 'to': to.written});
  Change.remove(Set<String> items)
    : this._('remove', {
        'items': [...items],
      });
  Change.share(String dot) : this._('share', {'with': dot});
  Change.unshare(String dot) : this._('unshare', {'with': dot});
  Change.delete() : this._('delete', const {});

  Change._again(this.method, this.id, this.args);

  /// One that a device kept, and that was sent before, perhaps: as it was,
  /// with nothing else in it. Null if it is none that is kept, or not whole.
  static Change? again(String method, String id, Map<String, Object?> args) {
    List<String> ids(List<Object?> items) => [...items.whereType<String>()];
    final said = switch ((method, args)) {
      ('title', {'title': final String title}) => {'title': title},
      ('write', {'seen': final String seen, 'text': final String text}) => {
        'seen': seen,
        'text': text,
      },
      // It has words, which are not dropped for want of a place.
      ('add', {'items': final List<Object?> items}) => {
        'items': [
          for (final item in items)
            if (item case {'id': final String id, 'text': final String text})
              {'id': id, 'text': text},
        ],
        'to': To._read(args['to']).written,
      },
      (
        'reword',
        {
          'item': final String item,
          'seen': final String seen,
          'text': final String text,
        },
      ) =>
        {'item': item, 'seen': seen, 'text': text},
      ('tick', {'items': final List<Object?> items, 'done': final bool done}) =>
        {'items': ids(items), 'done': done},
      ('move', {'item': final String item}) => switch (To._whole(args['to'])) {
        final to? => {'item': item, 'to': to.written},
        null => null,
      },
      ('remove', {'items': final List<Object?> items}) => {'items': ids(items)},
      _ => null,
    };
    if (said == null) return null;
    if (said['items'] case []) return null;
    return Change._again(method, id, said);
  }

  final String method;
  final String id;
  final Map<String, Object?> args;

  /// Which items it is about, of a tick or a removal.
  Set<String> get items => {...(args['items']! as List).cast<String>()};

  /// The new items of an addition.
  List<New> get added => [
    for (final item in args['items']! as List)
      (id: (item as Map)['id']! as String, text: item['text']! as String),
  ];

  /// Where they go, or one that is moved.
  To get to => To._read(args['to']);
}

class NoteClient {
  NoteClient(this._backend);

  final Backend _backend;

  Future<_Said> _call(String method, Map<String, Object?> args) async =>
      _map(await _backend.call(noteContract, 'note.$method', args));

  Future<People> people() async {
    final said = await _call('people', const {});
    Dot dot(Object? one) {
      final map = _map(one);
      final id = _need<String>(map, 'dot');
      final whose = _need<String?>(map, 'for');
      return Dot(
        id: id,
        name: _need<String?>(map, 'display') ?? id,
        kind: whose == null ? DotKind.person : DotKind.agent,
        agentOf: whose,
      );
    }

    return (
      me: dot(said['me']),
      others: [..._all(said, 'people', dot), ..._all(said, 'agents', dot)],
    );
  }

  /// The notes of the one here, the last changed first, from [after] on.
  Future<({List<Brief> notes, String? next})> list({String? after}) async {
    final said = await _call('list', {'after': ?after});
    return (
      notes: _all(said, 'notes', Brief._read),
      next: _need<String?>(said, 'next'),
    );
  }

  Future<NoteView> get(String note) async =>
      NoteView.read(await _call('get', {'note': note}));

  /// Makes a note of [text], or a list without one.
  Future<NoteView?> make(
    String title, {
    required String id,
    String? text,
    List<New> items = const [],
  }) async => _changed(
    await _call('make', {
      'id': id,
      'title': title,
      'what': text != null
          ? {'type': 'text', 'text': text}
          : {
              'type': 'list',
              'items': [
                for (final item in items) {'id': item.id, 'text': item.text},
              ],
            },
    }),
  );

  /// The note as it is then; null if it is no more, or not for the one here.
  Future<NoteView?> change(String note, Change change) async => _changed(
    await _call(change.method, {'note': note, 'id': change.id, ...change.args}),
  );

  NoteView? _changed(_Said said) =>
      said['note'] == null ? null : NoteView.read(said['note']);

  /// What changes from now on, and nothing of what was. It ends only with an
  /// error that following again would not mend by itself.
  Stream<NoteNews> follow() =>
      _backend.open(noteContract, 'note.follow').expand((event) sync* {
        switch (event.kind) {
          case 'ready':
            yield const Ready();
          case 'changed':
            final map = _map(event.data);
            yield Changed(
              _all(map, 'notes', _text).toSet(),
              list: _or(map, 'list', false),
            );
        }
      });
}

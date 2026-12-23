// What the owners of a home may say of its library, made up for the tests,
// with the rules of the services that the page leans on.

import 'package:kuri_shell/kuri_shell.dart';

typedef Said = Map<String, Object?>;

/// No answer came.
const lost = BackendError('unreachable', offline: true);

class FakeOwners implements Backend {
  /// By name: what each is, with its folder.
  final libraries = <String, ({int? id, String readers, String folder})>{};
  int minorRating = 3;
  bool minorUnrated = false;
  final ratings = const [
    (2, 'Early Childhood'),
    (3, 'Everyone'),
    (8, 'Teen'),
    (13, 'Adults Only 18+'),
  ];

  /// Nobody has rated them, in this order.
  final books = <Said>[];

  /// What was given: a series, and its rating.
  final rated = <int, int>{};

  final asked = <String>[];
  final args = <Said>[];

  /// Thrown at every request with that method while it is there.
  final refuses = <String, BackendError>{};

  /// What is done all the same, and its answer lost.
  final loses = <String>{};
  final holds = <String, Future<void>>{};
  int _ids = 0;

  void library(
    String name, {
    String readers = 'adults',
    String? folder,
    bool gone = false,
  }) => libraries[name] = (
    id: gone ? null : ++_ids,
    readers: readers,
    folder: folder ?? '/srv/books/${name.toLowerCase()}',
  );

  void unrated(int count) {
    for (var k = 1; k <= count; k++) {
      books.add({
        'id': k,
        'name': 'Book $k',
        'library': 1,
        'pages': 10,
        'format': 'pdf',
      });
    }
  }

  /// What was sent last with [method].
  Said sent(String method) => args[asked.lastIndexOf(method)];

  static Never _refuse(String code, [String? detail]) =>
      throw BackendError(code, message: detail);

  static const _takes = {
    'pub-library/1': {
      'rules': <String>{},
      'set_rules': {'libraries', 'minor_age_rating', 'minor_unrated'},
      'unrated': {'page', 'per_page'},
      'rate': {'series', 'rating'},
    },
    'pub-setup/1': {
      'add_library': {'name', 'folder'},
    },
  };

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    final a = (args as Map? ?? const {}).cast<String, Object?>();
    checkValue(a);
    asked.add(method);
    this.args.add(a);
    final takes = _takes[contract]?[method] ?? _refuse('no_such_method');
    if (a.keys.any((k) => !takes.contains(k))) _refuse('bad_request', '$a');
    await holds[method];
    if (refuses[method] case final e?) throw e;
    final answer = switch (method) {
      'rules' => _rules(),
      'set_rules' => _set(a),
      'unrated' => _unrated(a),
      'rate' => _rate(a),
      _ => _add(a),
    };
    checkValue(answer);
    if (loses.remove(method)) throw lost;
    return answer;
  }

  Said _rules() => {
    'libraries': [
      for (final MapEntry(key: name, value: l) in libraries.entries)
        {'id': ?l.id, 'name': name, 'readers': l.readers},
    ],
    'minor_age_rating': minorRating,
    'minor_unrated': minorUnrated,
    'ratings': [
      for (final (rating, title) in ratings) {'rating': rating, 'title': title},
    ],
  };

  Said _set(Said a) {
    for (final said in (a['libraries'] as List? ?? const []).cast<Map>()) {
      final name = said['name'] as String;
      final now = libraries[name] ?? _refuse('not_found', name);
      final readers = said['readers'] as String;
      if (!const {'nobody', 'adults', 'everyone'}.contains(readers)) {
        _refuse('bad_request', readers);
      }
      // One that is gone is not spoken of once nobody is to read it.
      if (now.id == null && readers == 'nobody') {
        libraries.remove(name);
      } else {
        libraries[name] = (id: now.id, readers: readers, folder: now.folder);
      }
    }
    minorRating = a['minor_age_rating'] as int? ?? minorRating;
    minorUnrated = a['minor_unrated'] as bool? ?? minorUnrated;
    return _rules();
  }

  Said _unrated(Said a) {
    final per = a['per_page'] as int? ?? 20;
    final from = ((a['page'] as int? ?? 1) - 1) * per;
    final items = books.skip(from).take(per).toList();
    return {'items': items, 'more': books.length > from + per};
  }

  Object? _rate(Said a) {
    final series = a['series']! as int;
    if (!books.any((b) => b['id'] == series)) _refuse('not_found');
    books.removeWhere((b) => b['id'] == series);
    rated[series] = a['rating']! as int;
    return null;
  }

  Said _add(Said a) {
    final name = a['name']! as String;
    final folder = a['folder']! as String;
    final there = libraries[name];
    if (there != null && there.id != null && there.folder != folder) {
      _refuse('conflict', 'there is a library named "$name" already');
    }
    if (there?.id == null) library(name, folder: folder);
    return {
      'id': libraries[name]!.id,
      'name': name,
      'folders': [folder],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

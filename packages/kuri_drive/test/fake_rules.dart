// What the owners of a home may say of its drive, made up for the tests, with
// the service's rules that the page leans on.

import 'dart:async';

import 'package:kuri_drive/src/api.dart' show driveContract;
import 'package:kuri_shell/kuri_shell.dart';

typedef Said = Map<String, Object?>;

class FakeRules implements Backend {
  /// The folders of each root, by their paths; those in them are there too.
  final folders = <String, Set<String>>{
    '/srv': {'family', 'family/2026', 'home', 'photos', 'photos/2026', 'scans'},
  };

  /// Roots on disks that take no change.
  final fixed = <String>{};

  /// Folders whose names no request can say, by root.
  final bad = <String, String>{};
  final places = <Said>[];

  final asked = <String>[];
  final args = <Said>[];

  /// Thrown at every request while set, or at those of [troubled].
  BackendError? trouble;
  Set<String>? troubled;

  /// The change is made, and its answer is lost.
  bool loses = false;

  /// Every answer waits for it.
  Future<void>? gate;
  int page = 100;
  int _ids = 0;

  Said share(
    String name, {
    String root = '/srv',
    String? dir,
    String kind = 'files',
    bool each = false,
    Said read = const {'group': 'owners'},
    Said write = const {'group': 'owners'},
    String? closed,
  }) {
    final place = {
      'place': 'p${++_ids}',
      'name': name,
      'kind': kind,
      'root': root,
      'dir': dir ?? name.toLowerCase(),
      if (each) 'each': true,
      'read': read,
      'write': write,
      if (fixed.contains(root)) 'only_read': true,
      if (closed != null) 'closed': {'code': 'not_found', 'detail': closed},
      'tag': 't1',
    };
    places.add(place);
    return place;
  }

  Said named(String name) => places.firstWhere((p) => p['name'] == name);

  /// Another owner changes it.
  void elsewhere(String name, Said to) {
    final at = places.indexWhere((p) => p['name'] == name);
    places[at] = {...places[at], ...to, 'tag': _next(places[at]['tag'])};
  }

  static String _next(Object? tag) =>
      't${int.parse((tag! as String).substring(1)) + 1}';

  static Never _refuse(String code, [String? detail]) =>
      throw BackendError(code, message: detail);

  static const _takes = {
    'all_places': <String>{},
    'roots': <String>{},
    'browse': {'root', 'dir', 'after', 'limit'},
    'add_place': {'root', 'dir', 'name', 'kind', 'each', 'read', 'write'},
    'change_place': {'place', 'tag', 'name', 'kind', 'read', 'write'},
    'remove_place': {'place', 'tag'},
  };

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    final a = (args as Map? ?? const {}).cast<String, Object?>();
    checkValue(a);
    asked.add(method);
    this.args.add(a);
    await gate;
    if (trouble case final e? when troubled?.contains(method) ?? true) throw e;
    if (contract != driveContract) _refuse('denied');
    final takes = _takes[method] ?? _refuse('no_such_method');
    if (a.keys.any((k) => !takes.contains(k))) _refuse('bad_request', '$a');
    final answer = _answer(method, a);
    checkValue(answer);
    if (loses) {
      loses = false;
      throw const BackendError('unreachable', offline: true);
    }
    return answer;
  }

  Object? _answer(String method, Said a) => switch (method) {
    'all_places' => [...places],
    'roots' => [
      for (final root in folders.keys) {'root': root},
    ],
    'browse' => _browse(a),
    'add_place' => _add(a),
    'change_place' => _alter(a),
    _ => _remove(a),
  };

  static bool _in(String dir, String folder) =>
      folder.isEmpty || dir == folder || dir.startsWith('$folder/');

  Said? _meeting(Object? root, String dir) => places
      .where(
        (p) =>
            p['root'] == root &&
            (_in(dir, p['dir']! as String) || _in(p['dir']! as String, dir)),
      )
      .firstOrNull;

  Object? _browse(Said a) {
    final root = a['root'];
    final dir = a['dir']! as String;
    final all = folders[root] ?? _refuse('not_found');
    if (dir.isNotEmpty && !all.contains(dir)) _refuse('not_found');
    final meets = _meeting(root, dir);
    if (meets != null && _in(dir, meets['dir']! as String)) {
      return {'free': false, 'place': meets['place'], 'items': <Said>[]};
    }
    final top = dir.isEmpty ? '' : '$dir/';
    final names = [
      for (final f in all)
        if (f.startsWith(top) && !f.substring(top.length).contains('/'))
          f.substring(top.length),
    ]..sort();
    final after = a['after'] as String?;
    final rest = [
      if (dir.isEmpty && after == null) ?bad[root],
      for (final n in names)
        if (after == null || n.compareTo(after) > 0) n,
    ];
    return {
      'free': meets == null,
      'items': [
        for (final n in rest.take(page))
          {
            'name': n,
            'free': n != bad[root] && _meeting(root, '$top$n') == null,
            'place': ?switch (_meeting(root, '$top$n')) {
              final p? when p['dir'] == '$top$n' => p['place'],
              _ => null,
            },
            if (n == bad[root]) 'bad': true,
          },
      ],
      if (rest.length > page) 'next': rest[page - 1],
    };
  }

  void _named(String name, {Object? except}) {
    if (name.isEmpty || name.trim() != name) _refuse('bad_name', '"$name"');
    if (places.any(
      (p) =>
          p['place'] != except &&
          (p['name']! as String).toLowerCase() == name.toLowerCase(),
    )) {
      _refuse('bad_name', 'another place is named "$name"');
    }
  }

  static void _who(Said a) {
    for (final who in [a['read'], a['write']]) {
      if (who == null) continue;
      final said = who as Map;
      if (!const {
        'nobody',
        'owners',
        'adults',
        'everyone',
      }.contains(said['group'])) {
        _refuse('bad_request', 'unknown group');
      }
      if (said['group'] == 'nobody' && said['persons'] != null) {
        _refuse('bad_name', 'nobody takes no persons');
      }
    }
    if ((a['read'] as Map?)?['group'] == 'nobody') _refuse('bad_request');
  }

  Object? _add(Said a) {
    final (root, dir) = (a['root'], a['dir']! as String);
    if (!(folders[root]?.contains(dir) ?? false) && dir.isNotEmpty) {
      _refuse('not_found');
    }
    _named(a['name']! as String);
    _who(a);
    if (_meeting(root, dir) case final p?) {
      _refuse('not_apart', 'it is, holds or is inside "${p['name']}"');
    }
    final closed = fixed.contains(root);
    final write =
        a['write'] as Said? ?? {'group': closed ? 'nobody' : 'owners'};
    if (closed && write['group'] != 'nobody') _refuse('read_only');
    return share(
      a['name']! as String,
      root: root! as String,
      dir: dir,
      kind: a['kind'] as String? ?? 'files',
      each: a['each'] as bool? ?? false,
      read: a['read'] as Said? ?? const {'group': 'owners'},
      write: write,
    );
  }

  int _seen(Said a) {
    final at = places.indexWhere((p) => p['place'] == a['place']);
    if (at < 0) _refuse('not_found');
    if (places[at]['tag'] != a['tag']) _refuse('conflict');
    return at;
  }

  Object? _alter(Said a) {
    final at = _seen(a);
    if (a['name'] case final String name) _named(name, except: a['place']);
    _who(a);
    return places[at] = {
      ...places[at],
      for (final key in const ['name', 'kind', 'read', 'write']) key: ?a[key],
      'tag': _next(a['tag']),
    };
  }

  Object? _remove(Said a) {
    places.removeAt(_seen(a));
    return null;
  }

  @override
  Future<Download> download(String contract, String method, [Object? args]) =>
      throw UnimplementedError();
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
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) => throw UnimplementedError();
}

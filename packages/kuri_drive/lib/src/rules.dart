// The part of `pub-drive/1` that the home's owners have: which folders are
// places, and who may look at them and change them.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart' show driveContract;

/// Some of the household; who is in one is the home's to say. An owner is in
/// each but [nobody].
enum Group {
  /// For who may change a place that is only looked at.
  nobody,
  owners,
  adults,
  everyone,

  /// One that a newer drive has. It is shown and never sent back.
  other;

  static Group _read(Object? said) =>
      switch (values.asNameMap()[said! as String]) {
        final group? => group,
        null => other,
      };
}

/// Who may do something: a group, and others by name.
@immutable
final class Allowed {
  const Allowed(this.group, [this.persons = const []]);

  final Group group;
  final List<String> persons;

  Map<String, Object?> get written => {
    'group': group.name,
    if (persons.isNotEmpty) 'persons': persons,
  };

  @override
  bool operator ==(Object other) =>
      other is Allowed &&
      other.group == group &&
      setEquals(other.persons.toSet(), persons.toSet());

  @override
  int get hashCode => Object.hash(group, Object.hashAllUnordered(persons));
}

/// A place as an owner sees it.
final class Rule {
  const Rule({
    required this.id,
    required this.name,
    required this.kind,
    required this.root,
    required this.dir,
    required this.each,
    required this.look,
    required this.change,
    required this.onlyRead,
    required this.closed,
    required this.tag,
  });

  final String id;
  final String name;

  /// As a place's.
  final String kind;

  /// The folder it is in on the home's machine, and its own from there.
  final String root;
  final String dir;

  /// Each person has a folder of their own in it, and sees no other. A place
  /// never becomes so, nor stops being so.
  final bool each;
  final Allowed look;
  final Allowed change;

  /// Its disk takes no change, so nobody can be let change it.
  final bool onlyRead;

  /// Why nobody gets anything from it now, in the drive's own words.
  final String? closed;

  /// Which state of it this is: a change says the one it was seen in.
  final String tag;

  String get folder => folderIn(root, dir);
}

/// [dir] of [root], as a person reads it.
String folderIn(String root, String dir) => dir.isEmpty
    ? root
    : root.endsWith('/')
    ? '$root$dir'
    : '$root/$dir';

/// A folder that may be made a place, or hold one that may.
final class Folder {
  const Folder({
    required this.name,
    required this.free,
    this.place,
    this.bad = false,
  });

  final String name;

  /// Whether it can be made a place as it is.
  final bool free;

  /// The place it is.
  final String? place;

  /// Its name is one no request can say.
  final bool bad;

  bool get opens => place == null && !bad;
}

/// Some of the folders in a folder, and whether that one can be a place.
typedef FolderPage = ({
  bool free,
  String? place,
  List<Folder> items,
  String? next,
});

/// The places as an owner sees them, and the changes made in them.
class Rules extends ChangeNotifier {
  Rules(this._backend);
  final Backend _backend;

  /// Null until they are known.
  List<Rule>? all;

  /// Why they could not be read the last time.
  BackendError? trouble;

  bool get reading => _reading != null;
  Future<void>? _reading;
  bool _gone = false;

  Rule? rule(String id) => all?.where((r) => r.id == id).firstOrNull;

  Future<T> _ask<T>(
    String method,
    T Function(Object? answer) read, [
    Map<String, Object?> args = const {},
  ]) async {
    final answer = await _backend.call(driveContract, method, args);
    try {
      return read(answer);
    } on TypeError catch (e) {
      throw BackendError('bad_answer', message: '$method: $e');
    }
  }

  /// Once for all who ask while the answer is on its way.
  Future<void> read() => _reading ??= _read().whenComplete(() {
    _reading = null;
    _tell();
  });

  Future<void> _read() async {
    _turn++;
    final turn = _turn;
    try {
      final now = await _ask(
        'all_places',
        (answer) => [for (final r in answer! as List) _rule(r as Map)],
      );
      // What was changed here meanwhile is newer than the answer.
      if (turn == _turn) all = now;
      trouble = null;
    } on BackendError catch (e) {
      trouble = e;
    }
  }

  /// Counts the readings and the changes.
  int _turn = 0;

  void _tell() {
    if (!_gone) notifyListeners();
  }

  /// The folders the drive was given, by their paths on its machine.
  Future<List<String>> roots() => _ask(
    'roots',
    (answer) => [for (final r in answer! as List) (r as Map)['root'] as String],
  );

  Future<FolderPage> browse(String root, String dir, {String? after}) =>
      _ask('browse', (answer) {
        final page = answer! as Map;
        return (
          free: page['free'] as bool,
          place: page['place'] as String?,
          items: [for (final f in page['items'] as List) _folder(f as Map)],
          next: page['next'] as String?,
        );
      }, {'root': root, 'dir': dir, 'after': ?after});

  /// Shares a folder. What is not said is the narrowest: the owners alone,
  /// or nobody where the disk takes no change.
  Future<Rule> add({
    required String root,
    required String dir,
    required String name,
    required String kind,
    bool each = false,
    Allowed? look,
    Allowed? change,
  }) => _change('add_place', {
    'root': root,
    'dir': dir,
    'name': name,
    'kind': kind,
    if (each) 'each': true,
    'read': ?look?.written,
    'write': ?change?.written,
  }, (all, made) => all.add(made));

  /// Changes what is said, and leaves the rest.
  Future<Rule> alter(
    Rule was, {
    String? name,
    String? kind,
    Allowed? look,
    Allowed? change,
  }) => _change(
    'change_place',
    {
      'place': was.id,
      'tag': was.tag,
      'name': ?name,
      'kind': ?kind,
      'read': ?look?.written,
      'write': ?change?.written,
    },
    (all, now) {
      final at = all.indexWhere((r) => r.id == now.id);
      at < 0 ? all.add(now) : all[at] = now;
    },
  );

  /// Shares it no longer. Every file in it stays where it is.
  Future<void> remove(Rule rule) => _done(() async {
    await _ask('remove_place', (_) {}, {'place': rule.id, 'tag': rule.tag});
    _now((all) => all.removeWhere((r) => r.id == rule.id));
  });

  Future<Rule> _change(
    String method,
    Map<String, Object?> args,
    void Function(List<Rule> all, Rule now) how,
  ) => _done(() async {
    final now = await _ask(method, (a) => _rule(a! as Map), args);
    _now((all) => how(all, now));
    return now;
  });

  void _now(void Function(List<Rule> all) how) {
    _turn++;
    all = [...?all];
    how(all!);
    _tell();
  }

  /// A change that got no answer may have been made all the same, and one
  /// refused may be so for what was changed meanwhile, or for itself, made the
  /// time before: what there is now is read again.
  Future<T> _done<T>(Future<T> Function() change) async {
    try {
      return await change();
    } on BackendError {
      await read();
      rethrow;
    }
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

Allowed _allowed(Object? said) {
  final who = said! as Map;
  return Allowed(Group._read(who['group']), [
    for (final person in who['persons'] as List? ?? const []) person as String,
  ]);
}

Rule _rule(Map r) => Rule(
  id: r['place'] as String,
  name: r['name'] as String,
  kind: r['kind'] as String,
  root: r['root'] as String,
  dir: r['dir'] as String,
  each: r['each'] as bool? ?? false,
  look: _allowed(r['read']),
  change: _allowed(r['write']),
  onlyRead: r['only_read'] as bool? ?? false,
  closed: switch (r['closed']) {
    final Map closed => closed['detail'] as String,
    _ => null,
  },
  tag: r['tag'] as String,
);

Folder _folder(Map f) => Folder(
  name: f['name'] as String,
  free: f['free'] as bool,
  place: f['place'] as String?,
  bad: f['bad'] as bool? ?? false,
);

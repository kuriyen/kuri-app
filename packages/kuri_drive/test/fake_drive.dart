// A home's drive made up for the tests, with the service's rules that the
// page leans on: tags, names that are taken, the trash, pages, and files that
// come and go in pieces.

import 'dart:async';
import 'dart:typed_data';

import 'package:kuri_drive/src/api.dart';
import 'package:kuri_shell/kuri_shell.dart' hide Entry;

class Node {
  Node.folder() : bytes = null, inside = {};
  Node.file(List<int> bytes) : bytes = Uint8List.fromList(bytes), inside = null;

  Uint8List? bytes;
  Map<String, Node>? inside;
  int modified = DateTime(2026, 12, 1, 9, 30).millisecondsSinceEpoch;
  int tag = ++_tags;
  bool link = false;
  bool bad = false;

  /// Its name is one no request can say.
  bool lost = false;

  bool get dir => inside != null;
  static int _tags = 0;

  Map<String, Object?> as(String name) => {
    'name': name,
    'dir': dir,
    'size': bytes?.length ?? 0,
    'modified': modified,
    'tag': lost ? '' : 't$tag',
    if (link) 'link': true,
    if (bad) 'bad': true,
  };
}

class FakePlace {
  FakePlace(
    this.name, {
    this.write = true,
    this.kind = 'files',
    this.own = false,
  });
  final String name;
  final bool write;
  final String kind;
  final bool own;
  final top = Node.folder();
  final trash = <String, (String path, Node node, int removed)>{};
}

typedef Args = Map<String, Object?>;

class FakeDrive implements Backend {
  FakeDrive([List<FakePlace>? places])
    : places =
          places ?? [FakePlace('Family'), FakePlace('Films', write: false)];

  List<FakePlace> places;

  /// What was asked, as `method path`.
  final asked = <String>[];
  final args = <Args>[];

  /// Thrown at every request while set.
  BackendError? trouble;

  /// Thrown likewise, though no shell should: it is no [BackendError].
  Error? breaks;

  /// Every answer waits for it.
  Future<void>? gate;

  /// How many entries a page holds at most.
  int page = 1000;

  /// How many bytes each stream of a file brings before it is cut, one for
  /// each that is opened; those after these are whole.
  final cuts = <int>[];

  /// Done to a file while it is sent, after its first piece.
  void Function()? meanwhile;

  /// The files on their way in, held until [release].
  bool holds = false;
  final sending = <FakeSending>[];

  Node put(String path, {List<int>? bytes, String place = 'Family'}) {
    var at = places.firstWhere((p) => p.name == place).top;
    final names = path.split('/');
    for (final name in names.take(names.length - 1)) {
      at = at.inside!.putIfAbsent(name, Node.folder);
    }
    return at.inside![names.last] = bytes == null
        ? Node.folder()
        : Node.file(bytes);
  }

  Node? at(String path, {String place = 'Family'}) =>
      _find(places.firstWhere((p) => p.name == place), path);

  static Node? _find(FakePlace place, String path) {
    Node? at = place.top;
    if (path.isEmpty) return at;
    for (final name in path.split('/')) {
      at = at?.inside?[name];
    }
    return at;
  }

  static Never _refuse(String code) => throw BackendError(code);

  FakePlace _place(Args a, {bool write = false}) {
    final place = places.where((p) => p.name == a['place']).firstOrNull;
    if (place == null) _refuse('not_found');
    if (write && !place.write) _refuse('read_only');
    return place;
  }

  Node _node(FakePlace place, String path, [Object? tag]) {
    final node = _find(place, path);
    if (node == null) _refuse('not_found');
    if (tag != null && tag != 't${node.tag}') _refuse('conflict');
    return node;
  }

  /// The folder a new name goes in, which must be free, whatever its case.
  Node _room(FakePlace place, String path, {String? except}) {
    final name = nameOf(path);
    if (RegExp(r'[\\:<>"|?*]|[. ]$').hasMatch(name)) _refuse('bad_name');
    final folder = _find(place, folderOf(path));
    if (folder == null || !folder.dir) _refuse('not_found');
    final taken = folder.inside!.keys.any(
      (n) => n != except && n.toLowerCase() == name.toLowerCase(),
    );
    if (taken) _refuse('conflict');
    return folder;
  }

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    final a = (args as Map? ?? const {}).cast<String, Object?>();
    checkValue(a);
    final path = a['path'] ?? a['dir'] ?? a['from'] ?? a['trashed'] ?? '';
    asked.add('$method $path'.trim());
    this.args.add(a);
    await gate;
    if (trouble case final e?) throw e;
    if (breaks case final e?) throw e;
    if (contract != driveContract) _refuse('denied');
    final answer = _answer(method, a);
    checkValue(answer);
    return answer;
  }

  Object? _answer(String method, Args a) {
    switch (method) {
      case 'places':
        return [
          for (final p in places)
            {
              'place': p.name,
              'name': p.name,
              'kind': p.kind,
              'write': p.write,
              if (p.own) 'own': true,
            },
        ];
      case 'list':
        final folder = _node(_place(a), a['dir']! as String);
        if (!folder.dir) _refuse('not_found');
        final names = folder.inside!.keys.toList()..sort();
        final after = a['after'] as String?;
        final rest = [
          for (final n in names)
            if (after == null || n.compareTo(after) > 0) n,
        ];
        final items = rest.take(page).toList();
        return {
          'items': [for (final n in items) folder.inside![n]!.as(n)],
          if (rest.length > page) 'next': items.last,
        };
      case 'stat':
        final path = a['path']! as String;
        return _node(_place(a), path).as(nameOf(path));
      case 'mkdir':
        final path = a['path']! as String;
        final folder = _room(_place(a, write: true), path);
        return (folder.inside![nameOf(path)] = Node.folder()).as(nameOf(path));
      case 'move':
        final place = _place(a, write: true);
        final (from, to) = (a['from']! as String, a['to']! as String);
        final node = _node(place, from, a['tag']);
        final room = _room(
          place,
          to,
          except: folderOf(from) == folderOf(to) ? nameOf(from) : null,
        );
        _find(place, folderOf(from))!.inside!.remove(nameOf(from));
        room.inside![nameOf(to)] = node;
        return node.as(nameOf(to));
      case 'remove':
        final place = _place(a, write: true);
        final path = a['path']! as String;
        final node = _node(place, path, a['tag']);
        _find(place, folderOf(path))!.inside!.remove(nameOf(path));
        return {'trashed': _trash(place, path, node)};
      case 'trash':
        final place = _place(a, write: true);
        final after = a['after'] as String?;
        final ids = place.trash.keys.toList().reversed.toList();
        final rest = after == null ? ids : ids.sublist(ids.indexOf(after) + 1);
        return {
          'items': [
            for (final id in rest.take(page))
              if (place.trash[id]! case (final path, final node, final at))
                {
                  'trashed': id,
                  'path': path,
                  'removed': at,
                  'dir': node.dir,
                  'size': node.bytes?.length ?? 0,
                },
          ],
          if (rest.length > page) 'next': rest[page - 1],
        };
      case 'restore':
        final place = _place(a, write: true);
        final was = place.trash[a['trashed']];
        if (was == null) _refuse('not_found');
        final (path, node, _) = was;
        _room(place, path).inside![nameOf(path)] = node;
        place.trash.remove(a['trashed']);
        return node.as(nameOf(path));
      default:
        throw BackendError('no_such_method', message: method);
    }
  }

  static String _trash(FakePlace place, String path, Node node) {
    final id = 'trash-${place.trash.length + 1}';
    place.trash[id] = (
      path,
      node,
      DateTime(2026, 12, 2).millisecondsSinceEpoch,
    );
    return id;
  }

  @override
  Future<Download> download(
    String contract,
    String method, [
    Object? args,
  ]) async {
    final a = (args! as Map).cast<String, Object?>();
    asked.add('$method ${a['path']} ${a['offset']}');
    this.args.add(a);
    await gate;
    if (trouble case final e?) throw e;
    final node = _node(_place(a), a['path']! as String, a['tag']);
    final offset = a['offset']! as int;
    if (offset > node.bytes!.length) _refuse('bad_range');
    return _Coming(this, node, offset, cuts.isEmpty ? null : cuts.removeAt(0));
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
  }) {
    final a = (args! as Map).cast<String, Object?>();
    asked.add('$method ${a['path']}');
    this.args.add(a);
    final sent = FakeSending(this, a, bytes, length);
    sending.add(sent);
    if (!holds) sent.release();
    return sent;
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) => throw UnimplementedError();
}

class _Coming implements Download {
  _Coming(this.home, this.node, this.offset, this.cut);
  final FakeDrive home;
  final Node node;
  final int offset;
  final int? cut;
  bool _cancelled = false;

  @override
  int? get length => null;
  @override
  String get type => '';
  @override
  void cancel() => _cancelled = true;

  @override
  late final Stream<List<int>> bytes = _bytes();

  Stream<List<int>> _bytes() async* {
    final was = node.tag;
    final all = node.bytes!;
    var sent = 0;
    const piece = 4;
    for (var at = offset; at < all.length; at += piece) {
      if (_cancelled) throw const BackendError('cancelled');
      final end = at + piece < all.length ? at + piece : all.length;
      if (cut != null && sent + end - at > cut!) {
        throw const BackendError('unreachable', offline: true);
      }
      // The last of it is kept back until it is seen to be what it was.
      if (end == all.length && node.tag != was) return;
      yield all.sublist(at, end);
      sent += end - at;
      home.meanwhile?.call();
      home.meanwhile = null;
    }
  }
}

class FakeSending implements Transfer {
  FakeSending(this.home, this.args, this._bytes, this._length) {
    _done.future.ignore();
  }

  final FakeDrive home;
  final Args args;
  final Stream<List<int>> _bytes;
  final int _length;
  final _progress = StreamController<int>.broadcast();
  final _done = Completer<Object?>();
  bool cancelled = false;

  @override
  Stream<int> get progress => _progress.stream;
  @override
  Future<Object?> get done => _done.future;

  void moved(int bytes) => _progress.add(bytes);

  /// Lets it go on: the drive takes it, or says why not.
  Future<void> release() async {
    await null;
    if (_done.isCompleted) return;
    try {
      if (home.trouble case final e?) throw e;
      final place = home._place(args, write: true);
      final path = args['path']! as String;
      final tag = args['replace'];
      final Node folder;
      if (tag == null) {
        folder = home._room(place, path);
      } else {
        final old = home._node(place, path, tag);
        FakeDrive._trash(place, path, old);
        folder = FakeDrive._find(place, folderOf(path))!;
      }
      final all = <int>[];
      await for (final part in _bytes) {
        all.addAll(part);
        _progress.add(all.length);
      }
      if (_done.isCompleted) return;
      if (all.length != _length) throw const BackendError('unreadable');
      final node = folder.inside![nameOf(path)] = Node.file(all);
      _done.complete({'entry': node.as(nameOf(path))});
    } on BackendError catch (e) {
      if (!_done.isCompleted) _done.completeError(e);
    }
  }

  @override
  void cancel() {
    cancelled = true;
    if (!_done.isCompleted) {
      _done.completeError(const BackendError('cancelled'));
    }
  }
}

PickedFile file(String name, [List<int> bytes = const [1, 2, 3]]) => PickedFile(
  name: name,
  type: '',
  length: bytes.length,
  open: () => Stream.value(bytes),
);

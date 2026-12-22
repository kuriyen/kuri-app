// The contract `pub-drive/1`: a home's files, in the places it shares.

import 'package:kuri_shell/kuri_shell.dart';

const driveContract = 'pub-drive/1';

/// A folder the home shares, and whether this person may change what is in
/// it. The service alone knows that: it is never worked out here.
final class Place {
  const Place({
    required this.id,
    required this.name,
    this.kind = 'files',
    this.write = false,
    this.own = false,
  });

  final String id;
  final String name;

  /// `files`, `books`, `video`, `music`, `games`, or one not known here.
  final String kind;
  final bool write;

  /// What is in it is this person's alone: each has a folder of their own.
  final bool own;
}

/// A file, a folder or a link.
final class Item {
  const Item({
    required this.name,
    required this.dir,
    required this.size,
    required this.modified,
    required this.tag,
    this.link = false,
    this.bad = false,
  });

  final String name;
  final bool dir;

  /// In bytes; 0 for a folder.
  final int size;
  final DateTime modified;

  /// Which content it holds. A change says the tag it was seen with, and is
  /// refused if that is no longer the one.
  final String tag;

  /// It points elsewhere: it is listed, and never opened.
  final bool link;

  /// Its name is one that not every computer can open, and that the drive
  /// would give nothing.
  final bool bad;

  /// Whether it may be renamed, moved or removed here.
  bool get changes => !link && !bad;

  /// Whether what is in it can be read. One without a tag has a name that
  /// no request can say.
  bool get opens => !link && tag.isNotEmpty;
}

/// Something in a place's trash.
final class Trashed {
  const Trashed({
    required this.id,
    required this.path,
    required this.removed,
    required this.dir,
    required this.size,
  });

  final String id;

  /// Where it was, and where it is put back.
  final String path;
  final DateTime removed;
  final bool dir;
  final int size;
}

typedef Page<T> = ({List<T> items, String? next});

/// The folder [path] is in; the top of a place is the empty path.
String folderOf(String path) {
  final cut = path.lastIndexOf('/');
  return cut < 0 ? '' : path.substring(0, cut);
}

String nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

String within(String folder, String name) =>
    folder.isEmpty ? name : '$folder/$name';

/// Asks the drive for [method], and [read]s the answer. Whatever goes wrong is
/// a [BackendError]: a screen that waits for the answer waits for nothing else.
Future<T> askDrive<T>(
  Backend backend,
  String method,
  T Function(Object? answer) read, [
  Map<String, Object?> args = const {},
]) async {
  final Object? answer;
  try {
    answer = await backend.call(driveContract, method, args);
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
  } on TypeError catch (e) {
    throw BackendError('bad_answer', message: '$method: $e');
  }
}

class DriveClient {
  const DriveClient(this._backend);
  final Backend _backend;

  /// The most a page holds.
  static const pageSize = 1000;

  Future<T> _ask<T>(
    String method,
    T Function(Object? answer) read, [
    Map<String, Object?> args = const {},
  ]) => askDrive(_backend, method, read, args);

  Future<List<Place>> places() => _ask(
    'places',
    (answer) => [for (final p in answer! as List) _place(p as Map)],
  );

  Future<Page<Item>> list(String place, String folder, {String? after}) => _ask(
    'list',
    (a) => _page(a, _item),
    {'place': place, 'dir': folder, 'after': after, 'limit': pageSize},
  );

  Future<Item> stat(String place, String path) =>
      _ask('stat', (a) => _item(a! as Map), {'place': place, 'path': path});

  Future<Item> makeFolder(String place, String path) =>
      _ask('mkdir', (a) => _item(a! as Map), {'place': place, 'path': path});

  Future<Item> move(
    String place, {
    required String from,
    required String to,
    required String tag,
  }) => _ask('move', (a) => _item(a! as Map), {
    'place': place,
    'from': from,
    'to': to,
    'tag': tag,
  });

  /// What it is called in the trash.
  Future<String> remove(String place, String path, {required String tag}) =>
      _ask('remove', (a) => (a! as Map)['trashed'] as String, {
        'place': place,
        'path': path,
        'tag': tag,
      });

  Future<Page<Trashed>> trash(String place, {String? after}) => _ask(
    'trash',
    (a) => _page(a, _trashed),
    {'place': place, 'after': after, 'limit': 200},
  );

  Future<Item> restore(String place, String trashed) => _ask(
    'restore',
    (a) => _item(a! as Map),
    {'place': place, 'trashed': trashed},
  );

  /// The bytes of a file from [offset] on, if it is still the one that has
  /// [tag].
  Future<Download> get(
    String place,
    String path, {
    required String tag,
    int offset = 0,
  }) => _backend.download(driveContract, 'get', {
    'place': place,
    'path': path,
    'offset': offset,
    'tag': tag,
  });

  /// Sends a file to [path], which must be free, or hold the file that has
  /// the tag [replace].
  Transfer put(String place, String path, PickedFile file, {String? replace}) =>
      _backend.upload(
        driveContract,
        'put',
        file.open(),
        name: file.name,
        type: file.type,
        length: file.length,
        args: {'place': place, 'path': path, 'replace': replace},
      );

  /// What [put] answers once the file is kept.
  static Item kept(Object? answer) {
    try {
      return _item((answer! as Map)['entry'] as Map);
    } on TypeError catch (e) {
      throw BackendError('bad_answer', message: 'put: $e');
    }
  }
}

DateTime _time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms! as int);

Page<T> _page<T>(Object? answer, T Function(Map) read) {
  final page = answer! as Map;
  return (
    items: [for (final item in page['items'] as List) read(item as Map)],
    next: page['next'] as String?,
  );
}

Place _place(Map p) => Place(
  id: p['place'] as String,
  name: p['name'] as String,
  kind: p['kind'] as String,
  write: p['write'] as bool,
  own: p['own'] as bool? ?? false,
);

Item _item(Map e) => Item(
  name: e['name'] as String,
  dir: e['dir'] as bool,
  size: e['size'] as int,
  modified: _time(e['modified']),
  tag: e['tag'] as String,
  link: e['link'] as bool? ?? false,
  bad: e['bad'] as bool? ?? false,
);

Trashed _trashed(Map t) => Trashed(
  id: t['trashed'] as String,
  path: t['path'] as String,
  removed: _time(t['removed']),
  dir: t['dir'] as bool,
  size: t['size'] as int,
);

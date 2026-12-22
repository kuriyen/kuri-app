// The places and folders as the page shows them, and the changes made in
// them. The drive says nothing by itself of what others change: a folder is
// asked for again whenever the person comes to it.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'order.dart';
import 'transfers.dart';

/// One folder as it was last seen.
class Listing {
  Listing(this.place, this.path);

  /// The id of the place it is in.
  final String place;
  final String path;

  List<Item> _entries = const [];
  List<Item> get entries => _entries;
  set entries(List<Item> entries) {
    _entries = entries;
    _inOrder = null;
  }

  /// Sorted once, and not each time it is drawn.
  List<Item>? _inOrder;

  /// Whether [entries] are the folder's: some of them already while the first
  /// answers come.
  bool loaded = false;
  bool loading = false;

  /// There are more than are shown: [Drive.most].
  bool cut = false;

  /// Why it could not be read the last time.
  BackendError? trouble;

  /// Since it was read whole.
  Stopwatch? _age;

  /// Counts the readings, so that only the last one is heard.
  int _turn = 0;
}

class Drive extends ChangeNotifier {
  Drive(Shell shell, {Future<void> Function(Duration)? pause})
    : host = shell.host,
      client = DriveClient(shell.backend) {
    transfers = Transfers(this, pause: pause);
  }

  final Host host;
  final DriveClient client;
  late final Transfers transfers;

  /// The most entries of one folder that are read.
  static const most = 20 * DriveClient.pageSize;

  /// How many folders are remembered, for the way back to them.
  static const _remembered = 40;

  /// What was read less long ago than this is not asked for again by coming
  /// back to it.
  static const _fresh = Duration(seconds: 5);

  bool _stopped = false;

  /// Null until they are known.
  List<Place>? places;
  BackendError? trouble;
  bool _asking = false;

  SortBy by = SortBy.name;
  bool down = false;

  final _folders = <(String, String), Listing>{};

  void _tell() {
    if (!_stopped) notifyListeners();
  }

  /// Once the page is first shown.
  Future<void> start() async {
    unawaited(readPlaces());
    final kept = await host.kept('order');
    if (kept == null) return;
    by = SortBy.values.asNameMap()[kept.split(' ').first] ?? SortBy.name;
    down = kept.endsWith(' down');
    _tell();
  }

  void sort(SortBy by, {required bool down}) {
    this.by = by;
    this.down = down;
    for (final l in _folders.values) {
      l._inOrder = null;
    }
    _tell();
    unawaited(host.keep('order', down ? '${by.name} down' : by.name));
  }

  /// What is in [l], as the person wants it sorted.
  List<Item> inOrder(Listing l) =>
      l._inOrder ??= ordered(l.entries, by: by, down: down);

  Place? place(String id) => places?.where((p) => p.id == id).firstOrNull;

  Future<void> readPlaces() async {
    if (_asking) return;
    _asking = true;
    try {
      places = await client.places();
      trouble = null;
    } on BackendError catch (e) {
      trouble = e;
    }
    _asking = false;
    _tell();
  }

  /// Whether a reading of the places is on its way.
  bool get asking => _asking;

  /// The folder as it was last seen. [come] asks for it.
  Listing folder(String place, String path) {
    final key = (place, path);
    // The one looked at last is the last to be forgotten.
    final l = _folders.remove(key) ?? Listing(place, path);
    _folders[key] = l;
    if (_folders.length > _remembered) _folders.remove(_folders.keys.first);
    return l;
  }

  /// The person came to [l]: what is old is asked for again, and shown
  /// meanwhile.
  void come(Listing l) {
    final age = l._age;
    if (l.loading || (age != null && age.elapsed < _fresh)) return;
    unawaited(read(l));
  }

  Future<void> read(Listing l) async {
    final turn = ++l._turn;
    l
      ..loading = true
      ..trouble = null;
    _tell();
    final found = <Item>[];
    String? after;
    try {
      do {
        final page = await client.list(l.place, l.path, after: after);
        if (turn != l._turn || _stopped) return;
        found.addAll(page.items);
        after = page.next;
        // The first time, what there is so far; later the old stays until
        // the new is whole.
        if (!l.loaded || l._age == null) {
          l
            ..entries = [...found]
            ..loaded = true;
          _tell();
        }
      } while (after != null && found.length < most);
      l
        ..entries = found
        ..cut = after != null
        .._age = (Stopwatch()..start());
    } on BackendError catch (e) {
      if (turn != l._turn || _stopped) return;
      l.trouble = e;
      if (e.code == 'not_found') {
        l
          ..entries = const []
          ..loaded = false
          .._age = null;
        // It may be the place that is not there any more.
        unawaited(readPlaces());
      }
    }
    l.loading = false;
    _tell();
  }

  /// What is in a folder is known to have changed, by this page.
  void _changed(
    String place,
    String folder,
    void Function(List<Item> entries) how,
  ) {
    final l = _folders[(place, folder)];
    if (l == null || !l.loaded) return;
    final entries = [...l.entries];
    how(entries);
    l.entries = entries;
    _tell();
    // What is on its way may be from before.
    if (l.loading) unawaited(read(l));
  }

  /// [entry] is in [folder] now, in place of what had its name.
  void has(String place, String folder, Item entry) =>
      _changed(place, folder, (entries) {
        entries
          ..removeWhere((e) => e.name == entry.name)
          ..add(entry);
      });

  void _lost(String place, String path) {
    _folders.removeWhere(
      (key, _) =>
          key.$1 == place && (key.$2 == path || key.$2.startsWith('$path/')),
    );
    _changed(place, folderOf(path), (entries) {
      entries.removeWhere((e) => e.name == nameOf(path));
    });
  }

  /// [name] as it is given to the drive, or why it cannot be.
  static String _named(String name) {
    final plain = name.trim();
    if (plain.isEmpty || plain.contains('/')) {
      throw const BackendError('bad_name');
    }
    return plain;
  }

  Future<Item> makeFolder(String place, String folder, String name) async {
    final path = within(folder, _named(name));
    try {
      final made = await client.makeFolder(place, path);
      has(place, folder, made);
      return made;
    } on BackendError catch (e) {
      if (e.code == 'conflict') throw const BackendError('taken');
      rethrow;
    }
  }

  Future<Item> rename(String place, String path, Item entry, String name) =>
      move(place, path, entry, within(folderOf(path), _named(name)));

  /// Moves what is at [path], seen as [entry], to [to]. Fails with `conflict`
  /// if it is not what was seen, and with `taken` if [to] is not free.
  Future<Item> move(String place, String path, Item entry, String to) async {
    final Item moved;
    try {
      moved = await client.move(place, from: path, to: to, tag: entry.tag);
    } on BackendError catch (e) {
      // The drive has one word for both. Where it is still what was seen, it
      // was the name, or one that differs from it only in large and small
      // letters.
      if (e.code != 'conflict') rethrow;
      final now = await find(place, path);
      throw now?.tag == entry.tag ? const BackendError('taken') : e;
    }
    _lost(place, path);
    has(place, folderOf(to), moved);
    return moved;
  }

  /// What is at [path] now; null if nothing is, or nobody can say.
  Future<Item?> find(String place, String path) async {
    try {
      return await client.stat(place, path);
    } on BackendError {
      return null;
    }
  }

  /// Puts it in the trash, and answers how to have it back.
  Future<Future<void> Function()> remove(
    String place,
    String path,
    Item entry,
  ) async {
    final trashed = await client.remove(place, path, tag: entry.tag);
    _lost(place, path);
    return () => restore(place, trashed, path);
  }

  Future<void> restore(String place, String trashed, String path) async {
    try {
      has(place, folderOf(path), await client.restore(place, trashed));
    } on BackendError catch (e) {
      throw switch (e.code) {
        'conflict' => const BackendError('taken'),
        'not_found' => const BackendError('no_way_back'),
        _ => e,
      };
    }
  }

  void stop() {
    _stopped = true;
    transfers.stop();
  }
}

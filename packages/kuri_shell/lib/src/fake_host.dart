import 'dart:async';

import 'package:flutter/foundation.dart';

import 'host.dart';

/// A [Host] for tests: does what a shell would where that is plain, and
/// keeps the rest for the test to look at.
final class FakeHost implements Host {
  FakeHost({String place = '', this.others = const {}, this.picks = const []})
    : place = ValueNotifier(place);

  /// The other apps this shell has.
  final Set<String> others;

  /// What the person picks when they are asked for files.
  List<PickedFile> picks;

  /// What answers [fetch].
  Fetched Function(Uri url, Map<String, String> headers)? outside;

  @override
  final ValueNotifier<String> place;
  @override
  final ValueNotifier<bool> seen = ValueNotifier(true);
  @override
  final ValueNotifier<WindowForm> form = ValueNotifier(WindowForm.normal);
  @override
  final ValueNotifier<bool> dragged = ValueNotifier(false);

  final StreamController<List<PickedFile>> _dropped =
      StreamController.broadcast();
  final List<String> _before = [];

  /// The apps opened, and where.
  final List<(String id, String place)> opened = [];
  final Map<String, Notice> notices = {};
  int count = 0;
  @override
  String zone = 'Asia/Shanghai';

  final Map<String, String> store = {};
  final List<(String name, String type, List<int> bytes)> saved = [];

  /// Whether the person says where a file is to go, or changes their mind.
  bool saves = true;
  final List<Uri> links = [];

  /// Lets go of [files] over the app.
  void drop(List<PickedFile> files) {
    dragged.value = false;
    _dropped.add(files);
  }

  @override
  Stream<List<PickedFile>> get dropped => _dropped.stream;

  final StreamController<List<PickedFile>> _pasted =
      StreamController.broadcast();

  /// Pastes [files] into the app.
  void paste(List<PickedFile> files) => _pasted.add(files);

  @override
  Stream<List<PickedFile>> get pasted => _pasted.stream;

  @override
  void go(String place, {bool replace = false}) {
    if (!replace) _before.add(this.place.value);
    this.place.value = place;
  }

  @override
  void back() {
    if (_before.isNotEmpty) place.value = _before.removeLast();
  }

  @override
  bool has(String id) => others.contains(id);

  @override
  Future<bool> open(String id, [String place = '']) async {
    if (!has(id)) return false;
    opened.add((id, place));
    return true;
  }

  @override
  Future<bool> ask(WindowForm form) async {
    this.form.value = form;
    return true;
  }

  @override
  void notify(Notice notice) {
    if (!seen.value) notices[notice.id] = notice;
  }

  @override
  void withdraw(String id) => notices.remove(id);

  @override
  void badge(int count) => this.count = count;

  @override
  Future<String?> kept(String key) async => store[key];

  @override
  Future<void> keep(String key, String? value) async =>
      value == null ? store.remove(key) : store[key] = value;

  @override
  Future<List<PickedFile>> pickFiles({
    bool many = true,
    List<String> kinds = const [],
  }) async => many ? picks : picks.take(1).toList();

  @override
  Future<bool> saveFile(
    String name,
    String type,
    Stream<List<int>> bytes, {
    int? length,
  }) async {
    if (!saves) return false;
    saved.add((name, type, [await for (final b in bytes) ...b]));
    return true;
  }

  @override
  void openLink(Uri link) => links.add(link);

  @override
  Future<Fetched> fetch(
    Uri url, {
    Map<String, String> headers = const {},
  }) async => outside!(url, headers);
}

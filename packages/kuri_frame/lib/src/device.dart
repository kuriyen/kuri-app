// What the shell needs of the device it runs on. `device_web.dart` has the
// browser's.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'trail.dart';

abstract interface class Device {
  BrowserHistory get history;

  /// Whether the page is in sight at all.
  ValueListenable<bool> get visible;

  /// Asked when the page is about to be closed or loaded again: whether
  /// something would be lost. Then the browser asks the person.
  set loses(bool Function()? ask);

  /// As [Host.zone].
  String get zone;

  /// Short texts kept on this device, by [key]; null where there is none.
  String? read(String key);
  void write(String key, String? text);

  Future<List<PickedFile>> pickFiles({
    required bool many,
    required List<String> kinds,
  });

  /// Whether files are being dragged over the page, and those let go. A file
  /// is never the browser's to open, which would end the page. [takes] says
  /// whether anybody would take one now, for the pointer to show.
  ValueListenable<bool> get dragged;
  Stream<List<PickedFile>> get dropped;
  set takes(bool Function()? ask);

  /// Is given the files that are pasted, and says whether anybody took them:
  /// if not, the browser does with the paste what it would.
  set pastes(bool Function(List<PickedFile> files)? take);

  /// As [Host.saveFile].
  Future<bool> saveFile(
    String name,
    String type,
    Stream<List<int>> bytes, {
    int? length,
  });
  void openLink(Uri link);
  Future<Fetched> fetch(Uri url, Map<String, String> headers);
}

/// A device of nothing but memory: for tests, and where the app does not run
/// for people yet.
class MemoryDevice implements Device {
  MemoryDevice({String at = ''}) : history = MemoryHistory(at);

  @override
  final MemoryHistory history;
  @override
  final ValueNotifier<bool> visible = ValueNotifier(true);
  @override
  bool Function()? loses;

  @override
  String zone = 'UTC';

  final Map<String, String> texts = {};
  @override
  String? read(String key) => texts[key];
  @override
  void write(String key, String? text) =>
      text == null ? texts.remove(key) : texts[key] = text;

  /// What the person picks when next asked.
  List<PickedFile> picks = const [];
  @override
  Future<List<PickedFile>> pickFiles({
    required bool many,
    required List<String> kinds,
  }) async => picks;

  @override
  final ValueNotifier<bool> dragged = ValueNotifier(false);
  final drops = StreamController<List<PickedFile>>.broadcast(sync: true);
  @override
  Stream<List<PickedFile>> get dropped => drops.stream;
  @override
  bool Function()? takes;
  @override
  bool Function(List<PickedFile> files)? pastes;

  final Map<String, List<int>> saved = {};
  @override
  Future<bool> saveFile(
    String name,
    String type,
    Stream<List<int>> bytes, {
    int? length,
  }) async {
    saved[name] = [await for (final part in bytes) ...part];
    return true;
  }

  final List<Uri> opened = [];
  @override
  void openLink(Uri link) => opened.add(link);

  /// What a fetch answers.
  Fetched answer = const Fetched(404, '');
  @override
  Future<Fetched> fetch(Uri url, Map<String, String> headers) async => answer;
}

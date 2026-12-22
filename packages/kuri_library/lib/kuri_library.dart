/// The home's books and a reader for them, as an app of whatever shell it is
/// listed in.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'src/home_library.dart';
import 'src/library.dart';
import 'src/library_client.dart';
import 'src/library_view.dart';
import 'src/sample_library.dart';

const libraryApp = KuriApp(
  id: 'library',
  names: {'en': 'Library', 'zh': '书库'},
  icon: Icons.auto_stories_outlined,
  contracts: {libraryContract},
  start: _Books.new,
);

class _Books extends Running {
  _Books(Shell shell)
    : _client = LibraryClient(shell.backend),
      _seen = shell.host.seen {
    _seen.addListener(_leaves);
  }

  final LibraryClient _client;
  final ValueListenable<bool> _seen;
  late final _places = PersonProgress(_client);

  /// The home's library, as the person here reads it; the sample where it
  /// cannot be reached, with why.
  late final _library = Library(
    HomeLibrary(_client),
    _places,
    fallback: (SampleLibrary(), sampleProgress()),
  );

  @override
  Widget page(BuildContext context) => LibraryTab(library: _library);

  /// Where the person is, is written a few seconds after they stop turning
  /// pages, and at once where they look elsewhere: a page that is closed goes
  /// out of sight first.
  void _leaves() {
    if (!_seen.value) unawaited(_places.flush());
  }

  /// A place that the home did not take. One that is only waiting for the
  /// pages to rest is not asked about.
  @override
  bool get loses => _places.failed;

  @override
  Future<bool> settle() async {
    await _places.flush();
    return _places.written;
  }

  @override
  void stop() {
    _seen.removeListener(_leaves);
    _places.stop();
  }
}

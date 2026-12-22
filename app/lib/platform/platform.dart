// What differs by platform and is this page's alone (package:kuri_home/page.dart
// has the rest): what the server says the app is, the harness's hooks, and
// saving a downloaded file. The web is the one platform so far;
// `platform_web.dart` replaces this file there.

import 'dart:typed_data';

import '../front.dart';

export 'package:pub_shelf/browser.dart';

void exposeHooks(Front front, Future<void> ready, String? ticket) {}

/// What the page's server says this app is; null where nothing says.
Future<ThisApp?> readThisApp() async => null;

/// The place of the page this browser was in last; null where none.
String? readPlace() => null;

/// Remembers the place of the page this browser is in.
void writePlace(String place) {}

/// Saves `bytes` on this device as a file `name` of media type `type`.
void saveFile(String name, Uint8List bytes, String type) =>
    throw UnsupportedError('saving files is for the web build, so far');

// What differs by platform and is this page's alone (package:kuri_home/page.dart
// has the rest): what the server says the app is, the harness's hooks,
// reaching Nexus, files for the patch tab, and saving a downloaded file. The
// web is the one platform so far; `platform_web.dart` replaces this file
// there.

import 'dart:typed_data';

import '../front.dart';
import '../nexus.dart';
import '../shelf.dart' show PickedArchive;

void exposeHooks(Front front, Future<void> ready, String? ticket) {}

/// What the page's server says this app is; null where nothing says.
Future<ThisApp?> readThisApp() async => null;

/// The place of the page this browser was in last; null where none.
String? readPlace() => null;

/// Remembers the place of the page this browser is in.
void writePlace(String place) {}

/// Fetches `url` by GET with `headers`, sending no cookie and no referrer.
Future<Fetched> fetchText(Uri url, Map<String, String> headers) =>
    throw UnsupportedError('fetching is for the web build, so far');

/// Asks the person for an archive on their machine; null if they chose none.
Future<PickedArchive?> pickArchive() async => null;

/// Saves `bytes` on this device as a file `name` of media type `type`.
void saveFile(String name, Uint8List bytes, String type) =>
    throw UnsupportedError('saving files is for the web build, so far');

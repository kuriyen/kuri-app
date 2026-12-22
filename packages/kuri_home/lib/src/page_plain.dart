// Where there is no page: tests, and what a native app will replace.

import 'package:kuri_link/kuri_link.dart' show ExternalLibrary;

/// The ticket the page was opened with: null for none, empty for one
/// that came damaged.
String? takeTicket() => null;

Future<ExternalLibrary> loadLibrary() =>
    throw UnsupportedError('kuri-pub\'s pages build for the web only, so far');

/// Opens `url` in a new tab, which cannot reach back into this page.
void openLink(Uri url) {}

/// Whether this browser last chose the dark theme; null where it never chose.
bool? readDarkMode() => null;

/// Remembers this browser's choice of theme; null for none.
void writeDarkMode(bool? dark) {}

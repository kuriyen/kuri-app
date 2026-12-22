// The web half of `page_plain.dart`, chosen by a conditional export.

import 'package:kuri_link/kuri_link.dart';
import 'package:web/web.dart' as web;

/// The ticket comes after the '#': a browser never sends that part to the
/// page's server, nor in a Referer. Read it once, then remove it from the
/// address bar and the history. A ticket cut or mistyped can hold a '%' that
/// is no escape: that is a damaged ticket, returned as empty. What begins
/// with '/' is a place in the page, and stays.
String? takeTicket() {
  final hash = web.window.location.hash;
  if (hash.isEmpty || hash.startsWith('#/')) return null;
  web.window.history.replaceState(
    null,
    '',
    web.window.location.pathname + web.window.location.search,
  );
  try {
    final ticket = Uri.decodeComponent(hash.substring(1)).trim();
    return ticket.isEmpty ? null : ticket;
  } on ArgumentError {
    return '';
  }
}

/// The module tools/build-page.sh writes from crates/kuri-pub-ffi.
Future<ExternalLibrary> loadLibrary() =>
    loadWebLibrary(root: 'pkg/kuri_pub_ffi');

/// Opens `url` in a new tab, which cannot reach back into this page.
void openLink(Uri url) {
  if (url.scheme != 'https' && url.scheme != 'http') return;
  web.window.open(url.toString(), '_blank', 'noopener,noreferrer');
}

const _darkKey = 'kuri-pub.dark';

/// Whether this browser last chose the dark theme; null where it never chose.
bool? readDarkMode() {
  try {
    return switch (web.window.localStorage.getItem(_darkKey)) {
      '1' => true,
      '0' => false,
      _ => null,
    };
  } catch (_) {
    return null; // storage refused, as in some private windows
  }
}

/// Remembers this browser's choice of theme; null for none.
void writeDarkMode(bool? dark) {
  try {
    if (dark == null) {
      web.window.localStorage.removeItem(_darkKey);
    } else {
      web.window.localStorage.setItem(_darkKey, dark ? '1' : '0');
    }
  } catch (_) {}
}

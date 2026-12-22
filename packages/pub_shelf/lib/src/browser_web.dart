// The web half of `browser_plain.dart`, chosen by a conditional export.

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../nexus.dart';
import '../shelf.dart' show PickedArchive;

/// A GET with no cookie and no referrer: the API key, when there is one,
/// goes in `headers` and only to the host `url` names.
Future<Fetched> fetchText(Uri url, Map<String, String> headers) async {
  final r = await web.window
      .fetch(
        url.toString().toJS,
        web.RequestInit(
          method: 'GET',
          headers: headers.jsify() as JSObject,
          credentials: 'omit',
          referrerPolicy: 'no-referrer',
          // A redirect would carry the key's header to wherever it leads.
          redirect: 'error',
          cache: 'no-store',
        ),
      )
      .toDart;
  return Fetched(r.status, (await r.text().toDart).toDart);
}

/// Asks the person for an archive on their machine; null if they chose none.
Future<PickedArchive?> pickArchive() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.zip,application/zip';
  final chosen = Completer<web.File?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      final files = input.files;
      if (!chosen.isCompleted) {
        chosen.complete(
          files == null || files.length == 0 ? null : files.item(0),
        );
      }
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!chosen.isCompleted) chosen.complete(null);
    }).toJS,
  );
  input.click();
  final file = await chosen.future;
  if (file == null) return null;
  // Its size is known before it is read: one too large is refused unread.
  return PickedArchive(file.name, file.size, () async {
    final buffer = await file.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  });
}

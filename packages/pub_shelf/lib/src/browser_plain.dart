// What the shelf needs of the platform. The web is the one platform so far:
// `browser_web.dart` replaces this file there.

import '../nexus.dart';
import '../shelf.dart' show PickedArchive;

/// Fetches `url` by GET with `headers`, sending no cookie and no referrer.
Future<Fetched> fetchText(Uri url, Map<String, String> headers) =>
    throw UnsupportedError('fetching is for the web build, so far');

/// Asks the person for an archive on their machine; null if they chose none.
Future<PickedArchive?> pickArchive() async => null;

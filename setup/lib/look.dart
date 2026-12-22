// Looking at a candidate before it is kept: a link from the home's previewer
// (docs/preview.md), opened in a tab of its own.

import 'package:kuri_home/depot.dart' show cborInt;
import 'package:kuri_home/home_app.dart';
import 'package:kuri_link/kuri_link.dart';

import 'platform/export.dart';

/// Kuri Link's name for the previewer (`kuri_pub::preview::APP`).
const previewApp = 'pub-preview';

/// A link that shows one candidate, once, within [lasts].
class Look {
  const Look(this.url, this.lasts);
  final Uri url;
  final Duration lasts;
}

class Previewer {
  Previewer(LinkClient client) : _app = HomeApp(client);

  /// Reaches the previewer at the first request, and again at the next if
  /// that failed.
  Previewer.reaching(Future<LinkClient> Function() reach)
    : _app = HomeApp.reaching(reach);

  final HomeApp _app;

  /// Asks for a link to `version`: `not_found` where it is no candidate
  /// this person may see, such as one that was kept meanwhile.
  Future<Look> look(String kind, String name, String version) async {
    final r =
        await _app.call('look', {
              'kind': kind,
              'name': name,
              'version': version,
            })
            as Map;
    final url = Uri.parse(r['url'] as String);
    // It is opened from this page: nothing but a page of the web is.
    if (!url.isScheme('https') && !url.isScheme('http')) {
      throw FormatException('the previewer sent no web address', '$url');
    }
    return Look(url, Duration(seconds: cborInt(r['secs'])));
  }

  /// Shows `version` in `tab`, which the page opened at the person's click:
  /// a browser lets a page open one only then, and the link takes a moment
  /// to come. Without a link the tab goes away again. Where the browser
  /// opened none, the link is returned, for the person to press.
  Future<Look?> show(
    String kind,
    String name,
    String version, {
    required EmptyTab? tab,
  }) async {
    final Look link;
    try {
      link = await look(kind, name, version);
    } catch (_) {
      tab?.close();
      rethrow;
    }
    if (tab == null) return link;
    tab.go(link.url);
    return null;
  }
}

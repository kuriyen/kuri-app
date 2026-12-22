// Looking at a candidate before it is kept: a link from the home's previewer
// (docs/preview.md), opened in a tab of its own. The candidate needs a home
// to show anything, so the link carries a ticket for that tab to pair with,
// which the home's setup service gives.

import 'dart:async';

import 'package:kuri_home/depot.dart' show cborInt;
import 'package:kuri_home/home_app.dart';
import 'package:kuri_link/kuri_link.dart';

import 'platform/export.dart';

/// Kuri Link's name for the previewer (`kuri_pub::preview::APP`).
const previewApp = 'pub-preview';

/// The setup service's name (`kuri_pub_setup::contract::APP`).
const setupApp = 'pub-setup';

/// A link that shows one candidate, once, within [lasts].
class Look {
  const Look(this.url, this.lasts);
  final Uri url;
  final Duration lasts;
}

class Previewer {
  /// Reaches the home's previewer and its setup service at the first request
  /// of each, and again at the next if that failed.
  Previewer(Future<LinkClient> Function(String app) reach)
    : _app = HomeApp.reaching(() => reach(previewApp)),
      _setup = HomeApp.reaching(() => reach(setupApp));

  final HomeApp _app;
  final HomeApp _setup;

  /// How long a link waits for its ticket. The link itself is good for a
  /// minute or two, and shows the candidate without one as well.
  static const ticketPatience = Duration(seconds: 10);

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

  /// A ticket for the preview page to pair with, and the page it is for;
  /// null where the home gives none, and then the candidate has only the
  /// pairing that this browser may keep from the last time.
  ///
  /// It is asked for every time: the preview page keeps its key and pairs
  /// with it again, so the home lists one device however often a person
  /// looks, and one that somebody unpaired is back.
  Future<({Uri page, String ticket})?> _ticket() async {
    try {
      final r = await _setup.call('look_ticket').timeout(ticketPatience) as Map;
      return (
        page: Uri.parse(r['link'] as String),
        ticket: r['ticket'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  /// [look]'s link with the ticket on it, as the previewer's opening page
  /// takes the two: `#SECRET.TICKET`. It goes on no link to another place
  /// than the one it is for.
  Future<Look> _lookPaired(String kind, String name, String version) async {
    final asked = _ticket(); // both at once: the tab is open and empty
    final link = await look(kind, name, version);
    final given = await asked;
    if (given == null || given.page.origin != link.url.origin) return link;
    final secret = link.url.fragment;
    final ticket = Uri.encodeComponent(given.ticket);
    return Look(link.url.replace(fragment: '$secret.$ticket'), link.lasts);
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
      link = await _lookPaired(kind, name, version);
    } catch (_) {
      tab?.close();
      rethrow;
    }
    if (tab == null) return link;
    tab.go(link.url);
    return null;
  }
}

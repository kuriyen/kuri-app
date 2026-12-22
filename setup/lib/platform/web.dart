// The web half of `plain.dart`, chosen by a conditional export.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'plain.dart' show EmptyTab;

export 'plain.dart' show EmptyTab;

class _WebTab implements EmptyTab {
  _WebTab(this._window);
  final web.Window _window;

  @override
  void go(Uri url) => _window.location.replace(url.toString());

  @override
  void close() => _window.close();
}

/// Opens an empty tab, at the person's click; null where the browser does
/// not let it.
EmptyTab? openEmptyTab() {
  final window = web.window.open('', '_blank');
  if (window == null) return null;
  // What it will show is code nobody read: it is not to reach this page.
  window.opener = null;
  window.document.title = 'Opening…';
  return _WebTab(window);
}

/// The app this page was opened for, as `kind/name`: an app's page names
/// itself when it leads here. Null where nothing says.
String? askedFor() => Uri.base.queryParameters['app'];

/// Calls `then` each time the person comes back to this page.
void onReturn(void Function() then) {
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) {
      if (web.document.visibilityState == 'visible') then();
    }).toJS,
  );
}

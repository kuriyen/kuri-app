// What this page needs of the platform and the home's other page does not
// (package:kuri_home/page.dart has the rest). The web is the one platform so
// far: `web.dart` replaces this file there.

/// A tab of the browser's, opened and still empty.
abstract interface class EmptyTab {
  /// Shows `url` in it.
  void go(Uri url);

  /// Takes it away.
  void close();
}

/// Opens an empty tab, at the person's click; null where the browser does
/// not let it.
EmptyTab? openEmptyTab() => null;

/// The app this page was opened for, as `kind/name`: an app's page names
/// itself when it leads here. Null where nothing says.
String? askedFor() => null;

/// Calls `then` each time the person comes back to this page.
void onReturn(void Function() then) {}

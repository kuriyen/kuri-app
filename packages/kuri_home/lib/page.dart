/// What a page needs of the platform it runs on, whichever page it is: the
/// ticket it was opened with, Kuri Link's library, opening a link, and the
/// theme this browser chose. The web is the one platform so far.
library;

export 'src/page_plain.dart' if (dart.library.js_interop) 'src/page_web.dart';

/// What the shelf needs of the browser: reaching Nexus, and a file from the
/// person's machine.
library;

export 'src/browser_plain.dart'
    if (dart.library.js_interop) 'src/browser_web.dart';

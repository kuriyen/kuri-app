/// The shell: apps as tabs of one page.
///
/// It knows nothing of who is here, how they came to be, or how their
/// services are reached: whoever mounts it says ([HomeShell]).
library;

export 'src/device.dart';
export 'src/device_plain.dart'
    if (dart.library.js_interop) 'src/device_web.dart';
export 'src/shell.dart';
export 'src/trail.dart';
export 'src/words.dart';

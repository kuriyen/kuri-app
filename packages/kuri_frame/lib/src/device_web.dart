// The browser as the shell's device, chosen by a conditional import.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:web/web.dart' as web;

import 'device.dart';
import 'pasted.dart';
import 'trail.dart';

/// Called before the app is run: from then on the address is the shell's, and
/// Flutter leaves it alone.
///
/// Where the person is stands behind `#/` in it, which works wherever the page
/// is served. With [paths] it is the address's path, `/chat/c/…`: the server
/// has to answer every one of them with this page, at the root of its origin.
Device thisDevice({bool paths = false}) {
  ui_web.urlStrategy = null;
  return _Browser(paths ? _Path() : _Fragment());
}

class _Browser implements Device {
  _Browser(this.history) {
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) => visible.value = _inSight).toJS,
    );
    web.window.addEventListener(
      'beforeunload',
      ((web.Event e) {
        // The browser asks in its own words.
        if (_loses?.call() ?? false) e.preventDefault();
      }).toJS,
    );
    _listenForFiles();
  }

  @override
  final BrowserHistory history;

  static bool get _inSight => web.document.visibilityState == 'visible';
  @override
  final ValueNotifier<bool> visible = ValueNotifier(_inSight);

  bool Function()? _loses;
  @override
  set loses(bool Function()? ask) => _loses = ask;

  @override
  String get zone {
    final said = _DateTimeFormat().resolvedOptions().timeZone;
    // Browsers that do not know say either.
    return said == null || said == 'Etc/Unknown' ? 'UTC' : said;
  }

  /// Refused in some private windows: then nothing is kept.
  @override
  String? read(String key) {
    try {
      return web.window.localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String key, String? text) {
    try {
      if (text == null) {
        web.window.localStorage.removeItem(key);
      } else {
        web.window.localStorage.setItem(key, text);
      }
    } catch (_) {}
  }

  @override
  Future<List<PickedFile>> pickFiles({
    required bool many,
    required List<String> kinds,
  }) {
    final done = Completer<List<PickedFile>>();
    // In the page, unseen: Safari may forget one that is not in it.
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..multiple = many
      ..accept = kinds.join(',')
      ..hidden = true.toJS;
    void end(List<PickedFile> files) {
      input.remove();
      if (!done.isCompleted) done.complete(files);
    }

    input
      ..addEventListener(
        'change',
        ((web.Event _) => end(_files(input.files))).toJS,
      )
      ..addEventListener('cancel', ((web.Event _) => end(const [])).toJS);
    web.document.body!.append(input);
    input.click();
    return done.future;
  }

  @override
  final ValueNotifier<bool> dragged = ValueNotifier(false);
  final _dropped = StreamController<List<PickedFile>>.broadcast();
  @override
  Stream<List<PickedFile>> get dropped => _dropped.stream;

  bool Function()? _takes;
  @override
  set takes(bool Function()? ask) => _takes = ask;

  bool Function(List<PickedFile>)? _pastes;
  @override
  set pastes(bool Function(List<PickedFile> files)? take) => _pastes = take;

  void _pasted(web.ClipboardEvent e) {
    final files = _files(e.clipboardData?.files);
    if (files.isEmpty) return;
    if (!meansFiles(e.clipboardData!.getData('text/plain'), {
      for (final f in files) f.name,
    }, normal: (text) => text.toJS.normalize('NFC').toDart)) {
      return;
    }
    if (_pastes?.call(files) ?? false) e.preventDefault();
  }

  void _listenForFiles() {
    // Text or a link dragged within the page stays the browser's.
    bool files(web.DragEvent e) =>
        e.dataTransfer?.types.toDart.any((t) => t.toDart == 'Files') ?? false;

    void on(String type, void Function(web.DragEvent) then) =>
        web.window.addEventListener(type, then.toJS);

    void over(web.DragEvent e) {
      if (!files(e)) return;
      // Said each time, or the browser does not let them go here.
      e.preventDefault();
      final taken = _takes?.call() ?? false;
      e.dataTransfer!.dropEffect = taken ? 'copy' : 'none';
      dragged.value = true;
    }

    on('dragenter', over);
    on('dragover', over);
    on('dragleave', (e) {
      // From one element to the next is not off the page.
      if (e.relatedTarget == null) dragged.value = false;
    });
    on('drop', (e) {
      dragged.value = false;
      if (!files(e)) return;
      e.preventDefault();
      _dropped.add(_files(e.dataTransfer!.files));
    });
    web.window.addEventListener('paste', _pasted.toJS);
  }

  /// From this many bytes on, a file goes straight to the disk where the
  /// browser can do that. Less, and it lands with the other downloads,
  /// without the person being asked where to.
  static const _large = 64 << 20;

  /// The most a browser that cannot is given to hold.
  static const _held = 2 << 30;

  @override
  Future<bool> saveFile(
    String name,
    String type,
    Stream<List<int>> bytes, {
    int? length,
  }) async {
    if (length != null && length >= _large) {
      if (globalContext.has('showSaveFilePicker')) {
        return _saveStraight(name, bytes);
      }
      if (length > _held) throw const BackendError('too_large');
    }
    // The browser may put a blob on the disk, and bytes of the page's it may
    // not: so they are handed over as they come.
    final parts = <web.BlobPart>[];
    var fresh = <web.BlobPart>[];
    var held = 0;
    await for (final part in bytes) {
      fresh.add(Uint8List.fromList(part).toJS);
      held += part.length;
      if (held < 16 << 20) continue;
      parts.add(web.Blob(fresh.toJS));
      fresh = [];
      held = 0;
    }
    final blob = web.Blob(
      [...parts, ...fresh].toJS,
      web.BlobPropertyBag(type: type),
    );
    final url = web.URL.createObjectURL(blob);
    final link = web.HTMLAnchorElement()
      ..href = url
      ..download = name
      ..hidden = true.toJS;
    web.document.body!.append(link);
    link
      ..click()
      ..remove();
    // Read once the download starts, which on a phone the person may have to
    // allow first.
    Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
    return true;
  }

  /// Nothing is there under its name before all of it is.
  static Future<bool> _saveStraight(
    String name,
    Stream<List<int>> bytes,
  ) async {
    final web.FileSystemFileHandle file;
    try {
      file = await _showSaveFilePicker(
        {'suggestedName': name}.jsify()! as JSObject,
      ).toDart;
    } catch (e) {
      // Told by its name: what JavaScript throws has no type to catch here.
      if ('$e'.startsWith('AbortError')) return false;
      rethrow;
    }
    final to = await file.createWritable().toDart;
    try {
      await for (final part in bytes) {
        await to.write(Uint8List.fromList(part).toJS).toDart;
      }
      await to.close().toDart;
    } catch (_) {
      await to.abort().toDart.catchError((_) => null);
      rethrow;
    }
    return true;
  }

  @override
  void openLink(Uri link) {
    // A letter and a call too: where the browser hands them to a web page, that
    // page would take the place of this one; and it asks whether to leave this
    // one before it hands them to anything.
    if (!const {'https', 'http', 'mailto', 'tel'}.contains(link.scheme)) return;
    web.window.open('$link', '_blank', 'noopener,noreferrer');
  }

  @override
  Future<Fetched> fetch(Uri url, Map<String, String> headers) async {
    final answer = await web.window
        .fetch(
          '$url'.toJS,
          web.RequestInit(
            headers: headers.jsify() as JSObject,
            credentials: 'omit',
            referrerPolicy: 'no-referrer',
            redirect: 'error',
            cache: 'no-store',
          ),
        )
        .toDart;
    return Fetched(answer.status, (await answer.text().toDart).toDart);
  }
}

/// Not in every browser, so not in package:web.
@JS('showSaveFilePicker')
external JSPromise<web.FileSystemFileHandle> _showSaveFilePicker(
  JSObject options,
);

extension on JSString {
  external JSString normalize(String form);
}

List<PickedFile> _files(web.FileList? files) => [
  for (var i = 0; i < (files?.length ?? 0); i++) _file(files!.item(i)!),
];

PickedFile _file(web.File f) => PickedFile(
  // A Mac may give the letters and their accents apart, which looks the same
  // and is another name.
  name: f.name.toJS.normalize('NFC').toDart,
  type: f.type,
  length: f.size,
  open: () => _read(f.stream()),
);

Stream<List<int>> _read(web.ReadableStream stream) async* {
  final reader = stream.getReader() as web.ReadableStreamDefaultReader;
  while (true) {
    final part = await reader.read().toDart;
    if (part.done) return;
    yield (part.value! as JSUint8Array).toDart;
  }
}

/// The page's address. How much lay open over a stop is kept beside it.
abstract class _Address implements BrowserHistory {
  _Address() {
    web.window.addEventListener(
      'popstate',
      ((web.Event _) => _moved?.call(now)).toJS,
    );
  }

  void Function(Stop stop)? _moved;
  @override
  set moved(void Function(Stop stop)? to) => _moved = to;

  /// The stop's `at` in the address, and the address of one.
  String get _at;
  String _url(String at);

  @override
  Stop get now {
    final state = web.window.history.state.dartify();
    return (
      at: _at,
      over: switch (state) {
        {'over': final num over} => over.toInt(),
        _ => 0,
      },
    );
  }

  static JSAny? _state(Stop stop) => {'over': stop.over}.jsify();

  @override
  void push(Stop stop) =>
      web.window.history.pushState(_state(stop), '', _url(stop.at));
  @override
  void replace(Stop stop) =>
      web.window.history.replaceState(_state(stop), '', _url(stop.at));
  @override
  void back() => web.window.history.back();
}

/// The part after `#/`, which the page's server never sees.
class _Fragment extends _Address {
  @override
  String get _at {
    final hash = web.window.location.hash;
    return hash.startsWith('#/') ? hash.substring(2) : '';
  }

  /// Whole, for a bare `#/…` would be taken from the page's base address.
  @override
  String _url(String at) {
    final here = web.window.location;
    return '${here.pathname}${here.search}#/$at';
  }
}

/// The path. What follows it, `?lang=`, stays as the page was opened.
class _Path extends _Address {
  @override
  String get _at => web.window.location.pathname.substring(1);

  /// With its origin: a path that began with two slashes would name another.
  @override
  String _url(String at) {
    final here = web.window.location;
    return '${here.origin}/$at${here.search}';
  }
}

@JS('Intl.DateTimeFormat')
extension type _DateTimeFormat._(JSObject _) implements JSObject {
  external _DateTimeFormat();
  external _Resolved resolvedOptions();
}

extension type _Resolved._(JSObject _) implements JSObject {
  external String? get timeZone;
}

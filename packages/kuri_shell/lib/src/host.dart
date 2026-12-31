import 'package:flutter/foundation.dart';

import 'backend.dart';

/// The shell around one app: where it is, the other apps, the window, and
/// the device. Each app has one of its own, which knows whose it is.
abstract interface class Host {
  /// Where in the app the person is: a relative address of the app's own,
  /// such as `c/direct_12ab`, empty for its start. The app shows whatever
  /// this says, and its start for one it does not know. It is in the
  /// browser's address, and outlives a reload.
  ValueListenable<String> get place;

  /// Goes to [place] in this app. Back then leads to where it was, unless
  /// [replace].
  void go(String place, {bool replace = false});

  /// As the device's own back: to the place before, in this app or in the
  /// one that opened it.
  void back();

  /// Whether this shell has the app [id].
  bool has(String id);

  /// Opens the app [id] at [place], which that app's documentation lists.
  /// False if it cannot. Nothing comes back from it: it may be in another
  /// program, never in a frame of this one.
  ///
  /// A place only points. The app opened shows what is there, and never says,
  /// fills in or answers anything because of it: whoever sent the person may
  /// be a program that others have changed.
  Future<bool> open(String id, [String place = '']);

  /// Whether the person can see this app now.
  ValueListenable<bool> get seen;

  ValueListenable<WindowForm> get form;

  /// Asks for another form. False if the shell will not: a phone has no
  /// small windows, and an app that did not say it can be small never is.
  Future<bool> ask(WindowForm form);

  /// Tells the person something while the app is not [seen]; otherwise
  /// nothing. The same [Notice.id] again takes the place of the one before.
  void notify(Notice notice);
  void withdraw(String id);

  /// The count beside the app's name; none for 0.
  void badge(int count);

  /// The time zone the device's clocks are in now, by its IANA name:
  /// `Asia/Shanghai`. `UTC` if the device does not say. It may be another
  /// each time it is asked: people travel.
  String get zone;

  /// A few short texts kept on this device, for this app and this account
  /// only. Not for what has to last: a browser may clear it. Nor is it a
  /// safe: whatever runs in the same program can read it.
  Future<String?> kept(String key);
  Future<void> keep(String key, String? value);

  /// Asks the person for files, of the [kinds] given (`.zip`), or any; none
  /// when they change their mind. They may still pick another kind.
  Future<List<PickedFile>> pickFiles({
    bool many = true,
    List<String> kinds = const [],
  });

  /// Whether files are being dragged over this app. Only the app that is
  /// [seen] hears of them; whatever comes of it, the shell keeps the browser
  /// from opening them itself, which would end the program.
  ValueListenable<bool> get dragged;

  /// The files let go over this app. A broadcast stream: with nobody
  /// listening they come to nothing.
  Stream<List<PickedFile>> get dropped;

  /// The files, or the picture, pasted while this app is [seen]. A broadcast
  /// stream: with nobody listening the paste is as if there were none. Text
  /// is pasted into the field that has the focus, and is not told of; nor is
  /// the picture of a text that some programs copy beside it.
  Stream<List<PickedFile>> get pasted;

  /// Hands the person a file. False when they change their mind.
  ///
  /// With [length], how long it is, a large one can go straight to where the
  /// person wants it, rather than be held whole until it is all there: they
  /// are asked at once, so call this from what they pressed, and let [bytes]
  /// begin when it is listened to. One that is too large for this device
  /// fails with a [BackendError] `too_large` before that.
  Future<bool> saveFile(
    String name,
    String type,
    Stream<List<int>> bytes, {
    int? length,
  });

  /// Opens a page outside, which cannot reach back, a letter to write
  /// (`mailto:`), or a telephone number to call (`tel:`), where something here
  /// makes calls. Any other kind of link does nothing.
  void openLink(Uri link);

  /// Reads [url], of an origin the app named in `KuriApp.outside`, with no
  /// cookie and no referrer. A redirect is an error and is not followed: the
  /// [headers], a key among them, would go along to wherever it points.
  Future<Fetched> fetch(Uri url, {Map<String, String> headers = const {}});
}

enum WindowForm { normal, small, full }

/// Something to tell the person. Pressed, it opens the app at [place], which
/// only points, as in [Host.open].
final class Notice {
  const Notice({
    required this.id,
    required this.title,
    this.body = '',
    this.place = '',
  });

  final String id;
  final String title;
  final String body;
  final String place;
}

final class PickedFile {
  const PickedFile({
    required this.name,
    required this.type,
    required this.length,
    required this.open,
  });

  final String name;

  /// Its media type, empty if the device does not know.
  final String type;
  final int length;
  final Stream<List<int>> Function() open;
}

final class Fetched {
  const Fetched(this.status, this.body, [this.headers = const {}]);

  final int status;
  final String body;
  final Map<String, String> headers;
}

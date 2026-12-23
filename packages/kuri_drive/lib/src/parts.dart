// What more than one of the drive's pages is drawn with.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show NotRead;
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'files.dart';
import 'strings.dart';

IconData iconOfPlace(String kind) => switch (kind) {
  'books' => Icons.menu_book_outlined,
  'video' => Icons.movie_outlined,
  'music' => Icons.music_note_outlined,
  'games' => Icons.sports_esports_outlined,
  _ => Icons.folder_shared_outlined,
};

IconData iconOf(Item item) => item.link
    ? Icons.link
    : item.dir
    ? Icons.folder_outlined
    : iconOfFile(item.name);

IconData iconOfFile(String name) => switch (kindOf(name)) {
  FileKind.picture => Icons.image_outlined,
  FileKind.video => Icons.movie_outlined,
  FileKind.sound => Icons.audiotrack_outlined,
  FileKind.words => Icons.article_outlined,
  FileKind.document => Icons.description_outlined,
  FileKind.packed => Icons.folder_zip_outlined,
  FileKind.other => Icons.insert_drive_file_outlined,
};

/// Says things at the foot of the page. It is taken before something is begun
/// and used after, when what was pressed may not be there any more.
class Teller {
  Teller.of(BuildContext context)
    : _messenger = ScaffoldMessenger.maybeOf(context),
      words = DriveStrings.of(context);

  final ScaffoldMessengerState? _messenger;
  final DriveStrings words;

  /// Says [text] for a while, with something to do about it.
  void say(String text, {String? action, VoidCallback? then}) {
    if (_messenger case final messenger? when messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            duration: Duration(seconds: action == null ? 5 : 8),
            persist: false,
            action: action == null
                ? null
                : SnackBarAction(label: action, onPressed: then!),
          ),
        );
    }
  }

  /// Says that something did not work, and why. Of what was changed
  /// elsewhere, [again] shows how it is now, once the person asks for it.
  void trouble(BackendError e, {VoidCallback? again}) {
    final stale = e.code == 'conflict' || e.code == 'not_found';
    say(
      words.why(e),
      action: stale && again != null ? words.readAgain : null,
      then: again,
    );
  }
}

/// Why something could not be read, and a way to try again.
class Trouble extends StatelessWidget {
  const Trouble({super.key, required this.why, required this.again});

  final BackendError why;
  final VoidCallback again;

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    return NotRead(words.why(why), tryAgain: words.tryAgain, again: again);
  }
}

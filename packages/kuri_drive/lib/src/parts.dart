// What more than one of the drive's pages is drawn with.

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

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

/// The top of a pane: what it shows, and what can be done there.
class Bar extends StatelessWidget {
  const Bar({
    super.key,
    required this.title,
    this.back,
    this.backTo,
    this.actions = const [],
  });

  final Widget title;
  final VoidCallback? back;

  /// Where [back] leads, said to whoever does not see it.
  final String? backTo;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 56),
    padding: EdgeInsets.fromLTRB(back == null ? 20 : 4, 6, 8, 6),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: WabColors.of(context).lineColor),
      ),
    ),
    child: Row(
      children: [
        if (back != null)
          IconButton(
            tooltip: backTo ?? DriveStrings.of(context).back,
            icon: const Icon(Icons.arrow_back),
            onPressed: back,
          ),
        Expanded(child: title),
        ...actions,
      ],
    ),
  );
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

/// [text] where something would be shown, and a way to try again.
class NotRead extends StatelessWidget {
  const NotRead(
    this.text, {
    super.key,
    required this.tryAgain,
    required this.again,
  });

  final String text;
  final String tryAgain;
  final VoidCallback again;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          TextButton(onPressed: again, child: Text(tryAgain)),
        ],
      ),
    ),
  );
}

/// Small letters under or beside something.
TextStyle small(BuildContext context) =>
    TextStyle(fontSize: 13, color: WabColors.of(context).mutedColor);

/// The notes of a home's people and agents, as an app of whatever shell it is
/// listed in.
library;

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'src/api.dart' show noteContract;
import 'src/notes.dart';
import 'src/notes_page.dart';

/// Its places: `n/ID`, a note.
const notesApp = KuriApp(
  id: 'notes',
  names: {'en': 'Notes', 'zh': '笔记'},
  icon: Icons.sticky_note_2_outlined,
  contracts: {noteContract},
  start: _Notes.new,
);

class _Notes extends Running {
  _Notes(this._shell);

  final Shell _shell;

  /// They are asked for once the page is shown: nobody is told of anything
  /// before that.
  late final _notes = Notes(_shell);

  @override
  Widget page(BuildContext context) => NotesPage(notes: _notes);

  @override
  bool get loses => _notes.unsaved;

  @override
  Future<bool> settle() => _notes.settle();

  @override
  void stop() => _notes.stop();
}

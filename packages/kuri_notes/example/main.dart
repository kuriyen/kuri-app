// The notes as a program by itself: this package, the least shell there is,
// and a home that is made up. That it can be built holds the package to what
// kuri_shell gives it; it is also a quick way to look at the pages.
//
//   tools/build-alone.sh kuri_notes

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_notes/kuri_notes.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../test/fake_notes.dart';

void main() => runApp(const NotesAlone());

class NotesAlone extends StatefulWidget {
  const NotesAlone({super.key});

  @override
  State<NotesAlone> createState() => _NotesAloneState();
}

class _NotesAloneState extends State<NotesAlone> {
  final _shell = _home();

  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: const [Locale('en'), Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: wabLight,
    darkTheme: wabDark,
    home: Alone(notesApp, shell: _shell),
  );
}

Shell _home() {
  final all = FakeNotes()..clock = DateTime.now();
  all
    ..text('ana', 'Where things are', 'The spare key: with Cy.')
    ..text(
      'bo',
      'Soup',
      'Two leeks, four potatoes.\nhttps://example.org/soup',
      shared: ['ana'],
    )
    ..list(
      'ana',
      'Groceries',
      ['Milk', 'Eggs', 'Rice', 'Bread'],
      done: ['Bread'],
      shared: ['bo', 'cy'],
    );
  return Shell(
    who: FakeHousehold('ana'),
    backend: all.at('ana'),
    host: FakeHost(),
  );
}

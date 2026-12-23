// The library as a program by itself: this package, the least shell there is, and
// a home that is made up. That it can be built holds the package to what
// kuri_shell gives it; it is also a quick way to look at the pages.
//
//   tools/build-alone.sh kuri_library

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuri_library/kuri_library.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../test/fake_library.dart';

void main() => runApp(const LibraryAlone());

class LibraryAlone extends StatefulWidget {
  const LibraryAlone({super.key});

  @override
  State<LibraryAlone> createState() => _LibraryAloneState();
}

class _LibraryAloneState extends State<LibraryAlone> {
  final _shell = Shell(
    who: FakeWho(),
    backend: FakeLibrary(),
    host: FakeHost(),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: const [Locale('en'), Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: wabLight,
    darkTheme: wabDark,
    home: Alone(libraryApp, shell: _shell),
  );
}

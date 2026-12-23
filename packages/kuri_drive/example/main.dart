// The files as a program by itself: this package, the least shell there is, and
// a home that is made up. That it can be built holds the package to what
// kuri_shell gives it; it is also a quick way to look at the pages.
//
//   tools/build-alone.sh kuri_drive

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuri_drive/kuri_drive.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../test/fake_drive.dart';

void main() => runApp(const DriveAlone());

class DriveAlone extends StatefulWidget {
  const DriveAlone({super.key});

  @override
  State<DriveAlone> createState() => _DriveAloneState();
}

class _DriveAloneState extends State<DriveAlone> {
  final _shell = Shell(
    who: FakeWho(),
    backend: FakeDrive()
      ..put('trip/notes.txt', bytes: utf8.encode('Bring water.'))
      ..put('list.txt', bytes: utf8.encode('Rice, tea')),
    host: FakeHost(),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: const [Locale('en'), Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: wabLight,
    darkTheme: wabDark,
    home: Alone(driveApp, shell: _shell),
  );
}

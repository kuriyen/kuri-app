// The chat as a program by itself: this package, the least shell there is, and
// a home that is made up. That it can be built holds the package to what
// kuri_shell gives it; it is also a quick way to look at the pages.
//
//   tools/build-alone.sh kuri_chat

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuri_chat/kuri_chat.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../test/fake_chat.dart';

void main() => runApp(const ChatAlone());

class ChatAlone extends StatefulWidget {
  const ChatAlone({super.key});

  @override
  State<ChatAlone> createState() => _ChatAloneState();
}

class _ChatAloneState extends State<ChatAlone> {
  final _shell = _talk();

  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: const [Locale('en'), Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: wabLight,
    darkTheme: wabDark,
    home: Alone(chatApp, shell: _shell),
  );
}

Shell _talk() {
  final home = FakeChat();
  final family = home.group('Family', ['ana', 'bo']);
  home
    ..say(family, 'bo', 'Dinner at seven?')
    ..say(home.direct('ana', 'bo'), 'bo', 'I have the tickets.');
  return Shell(
    who: FakeHousehold('ana'),
    backend: home.at('ana'),
    host: FakeHost(),
  );
}

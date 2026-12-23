// The library as a shell runs it: all it has is what the shell gives.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_library/kuri_library.dart';
import 'package:kuri_library/src/library_view.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';
import 'package:wabisabi/theme/wab_theme.dart';

import '../example/main.dart';
import 'fake_library.dart';

Future<Running> run(
  WidgetTester tester,
  FakeLibrary home, [
  FakeHost? host,
]) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = libraryApp.start(
    Shell(who: FakeWho(), backend: home, host: host ?? FakeHost()),
  );
  expect(home.asked, isEmpty, reason: 'nothing is read before it is shown');
  await tester.pumpWidget(
    MaterialApp(
      theme: WabTheme.materialTheme(lightTheme: true),
      home: Scaffold(body: Builder(builder: app.page)),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Opens Akira's first chapter and turns to its second page.
Future<void> turn(WidgetTester tester) async {
  await tester.tap(
    find.byWidgetPredicate((w) => w is BookCover && w.work.title == 'Akira'),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('1 · One'));
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('shows the home\'s books', (tester) async {
    await run(tester, FakeLibrary());
    expect(find.text('Bone'), findsWidgets);
  });

  testWidgets('shows a sample where the home has no library, and says so', (
    tester,
  ) async {
    await run(tester, FakeLibrary()..fails['series'] = fault('denied'));
    expect(find.text('天工開物'), findsOneWidget);
    expect(
      find.textContaining('pairing does not include the library'),
      findsOneWidget,
    );
  });

  testWidgets('writes where the person is before it is stopped', (
    tester,
  ) async {
    final home = FakeLibrary();
    final app = await run(tester, home);
    await turn(tester);
    expect(home.of('set_progress'), isEmpty, reason: 'the pages still turn');
    expect(await app.settle(), isTrue);
    expect(home.of('set_progress').single.args, {'chapter': 1000, 'page': 1});
    app.stop();
  });

  testWidgets('writes where the person is as they look elsewhere', (
    tester,
  ) async {
    final home = FakeLibrary();
    final host = FakeHost();
    final app = await run(tester, home, host);
    await turn(tester);
    // The pages are only resting: nobody is asked whether to close.
    expect(app.loses, isFalse);
    host.seen.value = false;
    await tester.pump();
    expect(home.of('set_progress').single.args, {'chapter': 1000, 'page': 1});

    host.seen.value = true;
    home.fails['set_progress'] = fault('storage');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 400));
    host.seen.value = false;
    await tester.pump();
    expect(app.loses, isTrue);
    home.fails.clear();
    host.seen.value = true;
    host.seen.value = false;
    await tester.pump();
    expect(app.loses, isFalse);
    app.stop();
  });

  testWidgets('says when it could not, and then writes no more', (
    tester,
  ) async {
    final home = FakeLibrary()..fails['set_progress'] = fault('storage');
    final app = await run(tester, home);
    await turn(tester);
    expect(await app.settle(), isFalse);
    home.fails.clear();
    final asked = home.of('set_progress').length;
    app.stop();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(minutes: 1));
    expect(home.of('set_progress'), hasLength(asked));
  });

  testWidgets('it runs as a program by itself', (tester) async {
    await tester.pumpWidget(const LibraryAlone());
    await tester.pumpAndSettle();
    expect(find.text('Akira'), findsWidgets);
    // And stops with it.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}

// The library in the person's own language: what a refusal is in words, and
// that on a Chinese device no screen has any other.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_library/src/home_library.dart';
import 'package:kuri_library/src/library.dart';
import 'package:kuri_library/src/library_client.dart';
import 'package:kuri_library/src/library_view.dart';
import 'package:kuri_library/src/sample_library.dart';
import 'package:kuri_library/src/strings.dart';
import 'package:kuri_shell/kuri_shell.dart' show BackendError;
import 'package:wabisabi/theme/wab_theme.dart';

import 'fake_library.dart';

/// What the made-up homes themselves call a book, a chapter, a shelf, a
/// language or a device; and a form that has no other name.
const names = {
  'Akira', 'Bone', 'Codex', 'Classics', 'Start', 'here', 'Later', 'Much', //
  'later', 'One', 'Two', 'Phone', 'lzh', 'mnc', 'mn', 'Mong', 'EPUB',
};

/// Each text and tooltip there is now, but for the names in it.
Iterable<String> english(WidgetTester tester) sync* {
  final said = [
    for (final t in tester.widgetList<RichText>(find.byType(RichText)))
      t.text.toPlainText(),
    for (final t in tester.widgetList<Tooltip>(find.byType(Tooltip)))
      t.message ?? '',
    for (final t in tester.widgetList<TextField>(find.byType(TextField)))
      t.decoration?.hintText ?? '',
  ];
  for (final text in said) {
    final words = RegExp('[A-Za-z]{2,}').allMatches(text).map((m) => m[0]);
    if (words.any((w) => !names.contains(w))) yield text;
  }
}

Future<void> show(
  WidgetTester tester,
  Library library, {
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: WabTheme.materialTheme(lightTheme: true),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('en'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: LibraryTab(key: ObjectKey(library), library: library),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('each refusal is told in words', () {
    final en = LibraryStrings.en;
    expect(
      en.why(fault('no_person', 'device abc')),
      startsWith('This device isn\'t paired for a person yet.'),
    );
    expect(
      en.why(fault('not_found', 'chapter 9')),
      'Not found, or not yours to read.',
    );
    for (final other in [
      fault('storage', 'kavita said 500'),
      const BackendError('unreachable', offline: true),
      StateError('broken'),
    ]) {
      expect(en.why(other), 'The library can\'t be reached right now.');
      expect(LibraryStrings.zh.why(other), '现在连不上书库。');
    }
    expect(
      en.why(fault('denied', 'no')),
      'This page\'s pairing does not include the library.',
    );
    expect(LibraryStrings.zh.troubles.keys, en.troubles.keys);
  });

  test('one is one', () {
    final en = LibraryStrings.en;
    expect((en.pages(1), en.pages(2)), ('1 page', '2 pages'));
    expect((en.volumes(1), en.chapters(3)), ('1 volume', '3 chapters'));
  });

  group('on a Chinese device', () {
    Library sample() => Library(
      SampleLibrary(),
      sampleProgress(),
      now: () => DateTime.utc(2026, 12, 14),
    );

    Library home(FakeLibrary bridge) {
      final client = LibraryClient(bridge);
      return Library(
        HomeLibrary(client),
        PersonProgress(client),
        fallback: (SampleLibrary(), MemoryProgress()),
      );
    }

    testWidgets('the sample: shelves, a book and the reader', (tester) async {
      await show(tester, sample());
      expect(find.text('在读'), findsOneWidget);
      expect(find.textContaining('第三冊 · 第 11 页，共 '), findsOneWidget);
      expect(find.text('在 Phone 上'), findsOneWidget);
      expect(english(tester), isEmpty);

      await tester.tap(find.text('三國志').last);
      await tester.pumpAndSettle();
      expect(find.text('开始读'), findsOneWidget);
      expect(find.text('Phone：第三冊，第 11 页'), findsOneWidget);
      expect(find.textContaining('从右往左', findRichText: true), findsOneWidget);
      expect(english(tester), isEmpty);

      await tester.tap(find.text('开始读'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('从右往左翻'), findsOneWidget);
      expect(find.byTooltip('各册'), findsOneWidget);
      expect(english(tester), isEmpty);
    });

    testWidgets('the home\'s: its shelves, on a phone too, and a search', (
      tester,
    ) async {
      final library = home(
        FakeLibrary(
          wanted: [],
          listItems: {
            30: const [
              {
                'chapter': 1101,
                'series': 11,
                'series_name': 'Bone',
                'title': '',
                'pages': 9,
                'format': 'epub',
              },
            ],
            31: const [],
          },
        ),
      );
      await show(tester, library);
      expect(find.text('所有的书'), findsNWidgets(2));
      expect(find.text('想读'), findsOneWidget);
      expect(find.text('书单'), findsOneWidget);
      expect(english(tester), isEmpty);
      for (final (shelf, says) in [
        ('Start here', 'EPUB，这里还不能读'),
        ('Later', '这个书单还是空的'),
        ('Much later', '没有找到，或者你不能读它。'),
        ('想读', '这个书架还是空的'),
      ]) {
        await tester.tap(find.widgetWithText(ListTile, shelf));
        await tester.pumpAndSettle();
        expect(find.text(says), findsOneWidget);
        expect(english(tester), isEmpty, reason: shelf);
      }
      await tester.enterText(find.byType(TextField), '什么也不是');
      await tester.pump(Library.searchAfter);
      await tester.pumpAndSettle();
      expect(find.text('没有找到「什么也不是」'), findsOneWidget);
      expect(english(tester), isEmpty);

      await show(tester, home(FakeLibrary()), size: const Size(400, 800));
      expect(find.widgetWithText(ChoiceChip, '想读'), findsOneWidget);
      expect(english(tester), isEmpty);
    });

    testWidgets('a series of the home\'s, in chapters', (tester) async {
      await show(tester, home(FakeLibrary()));
      await tester.tap(find.byType(BookCover).first);
      await tester.pumpAndSettle();
      expect(find.text('接着读：1 · Two，第 2 页'), findsOneWidget);
      expect(find.text('章节'), findsOneWidget);
      expect(find.text('3 页'), findsWidgets);
      expect(english(tester), isEmpty);
      await tester.tap(find.text('接着读：1 · Two，第 2 页'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('章节'), findsOneWidget);
      expect(english(tester), isEmpty);
    });

    testWidgets('and why it is not the home\'s', (tester) async {
      final bridge = FakeLibrary()..fails['series'] = fault('no_person');
      await show(tester, home(bridge));
      expect(find.textContaining('还没有配对给家里的某个人'), findsOneWidget);
      expect(find.textContaining('样书'), findsOneWidget);
      expect(english(tester), isEmpty);
    });
  });
}

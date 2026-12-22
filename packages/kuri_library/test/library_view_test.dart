// The library drawn from the sample: collections and search, a work's
// volumes, and another device's place offered without taking this one's.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_library/src/library.dart';
import 'package:kuri_library/src/library_view.dart';
import 'package:kuri_library/src/sample_library.dart';
import 'package:wabisabi/theme/wab_theme.dart';

/// The app's page on the sample library, at `size`.
Future<Library> openPage(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final library = Library(
    SampleLibrary(),
    sampleProgress(),
    now: () => DateTime.utc(2026, 12, 14),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: WabTheme.materialTheme(lightTheme: true),
      home: Scaffold(body: LibraryTab(library: library)),
    ),
  );
  await tester.pumpAndSettle();
  return library;
}

/// The titles on the shelf, in their order there.
List<String> shelved(WidgetTester tester) => [
  for (final c in tester.widgetList<BookCover>(find.byType(BookCover)))
    c.work.title,
];

void main() {
  group('the library', () {
    testWidgets('a collection narrows the shelf to it and those within it', (
      tester,
    ) async {
      await openPage(tester, const Size(1400, 1000));
      expect(shelved(tester), hasLength(6));

      await tester.tap(find.widgetWithText(ListTile, '史部'));
      await tester.pumpAndSettle();
      expect(shelved(tester), ['三國志', '史記', '书目答问']);

      await tester.tap(find.widgetWithText(ListTile, '正史'));
      await tester.pumpAndSettle();
      expect(shelved(tester), ['三國志', '史記']);
    });

    testWidgets('a search finds a title whatever form of its characters is '
        'typed', (tester) async {
      await openPage(tester, const Size(1400, 1000));
      await tester.enterText(find.byType(TextField), '書目');
      await tester.pumpAndSettle();
      expect(shelved(tester), ['书目答问']);

      await tester.enterText(find.byType(TextField), '三国');
      await tester.pumpAndSettle();
      expect(shelved(tester), ['三國志']);

      await tester.enterText(find.byType(TextField), '正史 司馬');
      await tester.pumpAndSettle();
      expect(shelved(tester), ['史記'], reason: 'every word, anywhere');
    });

    testWidgets('a work in many volumes lists them in order, and opens the '
        'one tapped', (tester) async {
      final library = await openPage(tester, const Size(1400, 1000));
      await tester.tap(find.widgetWithText(BookCover, '三國志'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkPage), findsOneWidget);

      final labels = ['第一冊', '第二冊', '第三冊', '第四冊', '第五冊', '第六冊'];
      final ys = [for (final l in labels) tester.getCenter(find.text(l)).dy];
      expect(ys, orderedEquals([...ys]..sort()));

      await tester.tap(find.text('第四冊'));
      await tester.pumpAndSettle();
      expect(find.text('三國志 · 第四冊'), findsOneWidget);
      expect(find.byKey(const ValueKey('page 3:1')), findsOneWidget);
      final work = library.works.firstWhere((w) => w.key == '三國志');
      expect(library.here(work)?.volume, 3);
    });

    testWidgets('a work\'s page says which way its pages turn on this '
        'device', (tester) async {
      final library = await openPage(tester, const Size(1400, 1000));
      final work = library.works.firstWhere((w) => w.key == '三國志');
      await tester.tap(find.widgetWithText(BookCover, '三國志'));
      await tester.pumpAndSettle();
      expect(find.textContaining('right to left'), findsOneWidget);
      library.turnDirection(work);
      await tester.pumpAndSettle();
      expect(find.textContaining('left to right'), findsOneWidget);
    });

    testWidgets('another device\'s place is offered, and this one\'s is '
        'kept apart', (tester) async {
      final library = await openPage(tester, const Size(1400, 1000));
      expect(find.text('On Phone'), findsOneWidget, reason: 'reading row');

      await tester.tap(find.widgetWithText(BookCover, '三國志'));
      await tester.pumpAndSettle();
      expect(find.text('Read'), findsOneWidget);
      final phone = find.text('Phone: 第三冊, p. 11');
      expect(phone, findsOneWidget);

      await tester.tap(phone);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page 2:11')), findsOneWidget);
      final work = library.works.firstWhere((w) => w.key == '三國志');
      expect(library.here(work)?.page, 11);
      expect(library.here(work)?.device, 'This browser');
    });
  });
}

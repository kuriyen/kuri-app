// The library in the page's shell, beside its other apps. The home in these
// tests has no library, so its sample shows, and says why.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_library/kuri_library.dart';
import 'package:kuri_pub_app/front.dart';
import 'package:kuri_pub_app/main.dart';
import 'package:kuri_pub_app/nexus.dart';
import 'package:kuri_pub_app/patch.dart';
import 'package:kuri_pub_app/shelf.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The page on an empty depot, at `size`.
Future<void> openPage(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final front = Front();
  await tester.runAsync(() => front.openOn(Depot(MemoryDepot())));
  await tester.pumpWidget(
    KuriPub(
      front: front,
      shelfFor: (d) => Shelf(
        d,
        fetch: (_, _) async => throw StateError('no Nexus in this test'),
        openKeys: NexusKey.open,
      ),
      hooks: PatchHooks(openLink: (_) {}, pickArchive: () async => null),
      packages: const [libraryApp],
    ),
  );
  await tester.pumpAndSettle();
}

/// The app's page, whose widget is the package's own.
final libraryPage = find.byWidgetPredicate(
  (w) => '${w.runtimeType}' == 'LibraryTab',
);

/// Which of the sample's works are on the shelf.
List<String> shelved() => [
  for (final title in ['三國志', '史記', '天工開物'])
    if (find.text(title).evaluate().isNotEmpty) title,
];

void main() {
  group('the page\'s places', () {
    testWidgets('a wide page opens on the library, beside the patch tab and '
        'the depot', (tester) async {
      await openPage(tester, const Size(1400, 1000));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(shelved(), hasLength(3));
      expect(
        find.textContaining('pairing does not include the library'),
        findsOneWidget,
      );

      await tester.tap(find.text('Depot'));
      await tester.pumpAndSettle();
      expect(find.text('The depot is empty.'), findsOneWidget);
      expect(shelved(), isEmpty);

      await tester.tap(find.text('Patch'));
      await tester.pumpAndSettle();
      expect(find.byType(PatchTab), findsOneWidget);
    });

    testWidgets('a phone has the places in a bar under them, and a place '
        'keeps its search when the page changes shape', (tester) async {
      await openPage(tester, const Size(400, 800));
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      await tester.enterText(find.byType(TextField), '天工');
      await tester.pumpAndSettle();
      expect(shelved(), ['天工開物']);
      final kept = tester.state(libraryPage);

      tester.view.physicalSize = const Size(1400, 1000);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(
        tester.state(libraryPage),
        same(kept),
        reason: 'the place itself is kept, not made again',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '天工',
      );
      expect(shelved(), ['天工開物']);
    });
  });
}

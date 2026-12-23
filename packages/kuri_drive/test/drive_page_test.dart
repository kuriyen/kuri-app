// The drive as a person has it before them: what they see and press, in a
// home whose files are made up.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/kuri_drive.dart';
import 'package:kuri_drive/src/spot.dart';
import 'package:kuri_shell/kuri_shell.dart' hide Entry;
import 'package:kuri_shell/testing.dart';
import 'package:wabisabi/theme/wab_theme.dart';

import '../example/main.dart';
import 'fake_drive.dart';

const offline = BackendError('unreachable', offline: true);

/// The smallest picture there is.
final dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6'
  'kgAAAABJRU5ErkJggg==',
);

class Page {
  Page(this.tester, this.home, this.host, this.app);

  final WidgetTester tester;
  final FakeDrive home;
  final FakeHost host;
  final Running app;

  Future<void> tap(Object what) async {
    await tester.tap(switch (what) {
      final Finder finder => finder,
      final String words => find.text(words),
      _ => throw ArgumentError(what),
    });
    await tester.pumpAndSettle();
  }

  /// Chooses [what] in the menu of the row called [name].
  Future<void> choose(String name, String what) async {
    await tap(find.byTooltip('More for $name'));
    await tap(what);
  }

  Future<void> name(String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }
}

const three = Size(1300, 800);
const wide = Size(900, 800);
const narrow = Size(390, 800);

Future<Page> open(
  WidgetTester tester, {
  Size size = wide,
  Spot at = const Start(),
  Locale locale = const Locale('en'),
  double text = 1,
  FakeDrive? home,
  void Function(FakeDrive home)? before,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final drive = home ?? FakeDrive();
  before?.call(drive);
  final host = FakeHost(place: at.written);
  final app = driveApp.start(Shell(who: FakeWho(), backend: drive, host: host));
  await tester.pumpWidget(
    MaterialApp(
      theme: WabTheme.materialTheme(lightTheme: true),
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(body: Builder(builder: app.page)),
    ),
  );
  addTearDown(app.stop);
  await tester.pumpAndSettle();
  return Page(tester, drive, host, app);
}

void files(FakeDrive home) => home
  ..put('trip/day 1/a.jpg', bytes: dot)
  ..put('trip/notes.txt', bytes: utf8.encode('Bring water.'))
  ..put('10.txt', bytes: [1, 2, 3])
  ..put('2.txt', bytes: [1])
  ..put('clip', place: 'Films', bytes: [1]);

void main() {
  group('with room for both', () {
    testWidgets('the first place is open beside the places', (tester) async {
      final page = await open(tester, before: files);
      expect(find.text('Films'), findsOneWidget);
      expect(find.text('Family'), findsNWidgets(2));
      final tops = [
        for (final name in ['trip', '2.txt', '10.txt'])
          tester.getTopLeft(find.text(name)).dy,
      ];
      expect(tops, [...tops]..sort(), reason: 'folders, then as one counts');
      expect(find.text('2026-12-01 09:30'), findsNWidgets(3));
      expect(find.text('3 B'), findsOneWidget);
      expect(page.host.place.value, '', reason: 'nobody went anywhere');
    });

    testWidgets('one goes down by the rows, and up by the names above', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      final title = tester.getTopLeft(find.text('Family').last).dx;
      await page.tap('trip');
      expect(page.host.place.value, 'in/Family/trip');
      expect(
        tester.getTopLeft(find.text('Family').last).dx,
        closeTo(title, 8),
        reason: 'the way begins where the title did',
      );
      await page.tap('day 1');
      expect(find.text('a.jpg'), findsOneWidget);
      await page.tap(find.widgetWithText(TextButton, 'Family'));
      expect(page.host.place.value, 'in/Family');
      expect(find.text('10.txt'), findsOneWidget);
    });

    testWidgets('a file takes the folder\'s stead, or stands beside it', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      await page.tap('10.txt');
      expect(page.host.place.value, 'at/Family/10.txt');
      expect(find.text('2.txt'), findsNothing);
      tester.view.physicalSize = three;
      await tester.pumpAndSettle();
      expect(find.text('2.txt'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      // From one file to the next is no way back.
      await page.tap('2.txt');
      await page.tap(find.byTooltip('Close'));
      expect(find.text('2.txt'), findsOneWidget);
      expect(page.host.place.value, '', reason: 'closing it was the way back');
    });
  });

  group('on a phone', () {
    testWidgets('one thing is shown at a time, and up is back', (tester) async {
      final page = await open(tester, size: narrow, before: files);
      expect(find.text('10.txt'), findsNothing);
      await page.tap('Family');
      expect(find.text('Films'), findsNothing);
      expect(find.text('3 B · 2026-12-01 09:30'), findsOneWidget);
      await page.tap('trip');
      await page.tap('notes.txt');
      expect(find.text('Bring water.'), findsOneWidget);
      await page.tap(find.byTooltip('To its folder'));
      expect(page.host.place.value, 'in/Family/trip');
      await page.tap(find.byTooltip('Up to Family'));
      await page.tap(find.byTooltip('To the places'));
      expect(page.host.place.value, '');
      // Each step up was the way back: there is nothing left behind.
      page.host.back();
      expect(page.host.place.value, '');
    });

    testWidgets('an address into the middle has a way up', (tester) async {
      final page = await open(
        tester,
        size: narrow,
        at: const InFolder('Family', 'trip/day 1'),
        before: files,
      );
      await page.tap(find.byTooltip('Up to trip'));
      expect(page.host.place.value, 'in/Family/trip');
    });

    testWidgets('large letters fit', (tester) async {
      final page = await open(
        tester,
        size: narrow,
        text: 2.5,
        at: const InFolder('Family'),
        before: (home) {
          files(home);
          home.put('a very long name indeed that goes on.txt', bytes: [1]);
        },
      );
      await page.tap('10.txt');
      expect(tester.takeException(), isNull);
    });
  });

  group('what there is', () {
    testWidgets('a home that shares nothing says so, as no error', (
      tester,
    ) async {
      await open(tester, home: FakeDrive([]));
      expect(find.text('Nothing is shared yet'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('a home that cannot be reached can be tried again', (
      tester,
    ) async {
      final page = await open(
        tester,
        before: (home) => files(home..trouble = offline),
      );
      expect(
        find.text('The drive can\'t be reached right now.'),
        findsOneWidget,
      );
      page.home.trouble = null;
      await page.tap('Try again');
      expect(find.text('trip'), findsOneWidget);
    });

    testWidgets('a page that is not paired for it says that', (tester) async {
      await open(
        tester,
        before: (home) => home.trouble = const BackendError('denied'),
      );
      expect(
        find.text('This page\'s pairing does not include the drive.'),
        findsOneWidget,
      );
    });

    testWidgets('a drive that waits for its setup says for whom', (
      tester,
    ) async {
      await open(
        tester,
        before: (home) => home.trouble = const BackendError('not_ready'),
      );
      expect(find.textContaining('an owner has to finish'), findsOneWidget);
    });

    testWidgets('a place of one\'s own says that nobody else sees it', (
      tester,
    ) async {
      final home = FakeDrive([FakePlace('Mine', own: true), FakePlace('Ours')]);
      await open(tester, home: home, size: narrow);
      expect(find.text('Only you see what is in it'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Only you see what is in it')).dy,
        lessThan(tester.getTopLeft(find.text('Ours')).dy),
      );
    });

    testWidgets('a name is not waited for for ever, whatever went wrong', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      await page.choose('trip', 'Rename');
      await page.name('journey');
      page.home.breaks = StateError('not a refusal');
      await page.tap(find.widgetWithText(FilledButton, 'Rename'));
      expect(find.text('That did not work.'), findsOneWidget);
      page.home.breaks = null;
      await page.tap(find.widgetWithText(FilledButton, 'Rename'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('journey'), findsOneWidget);
    });

    testWidgets('a place to look at offers no change', (tester) async {
      final page = await open(
        tester,
        at: const InFolder('Films'),
        before: files,
      );
      expect(
        find.text('You can look here, and not change anything.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Send files'), findsNothing);
      expect(find.byTooltip('Trash'), findsNothing);
      await page.tap(find.byTooltip('More for clip'));
      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      page.host.dragged.value = true;
      await tester.pump();
      expect(find.textContaining('Let go'), findsNothing);
      page.host.drop([file('a')]);
      await tester.pumpAndSettle();
      expect(page.home.asked.where((a) => a.startsWith('put')), isEmpty);
      page.host.dragged.value = false;
      await page.tap('clip');
      expect(find.text('Rename'), findsNothing);
    });

    testWidgets('a link is listed and leads nowhere', (tester) async {
      final page = await open(
        tester,
        before: (home) => home.put('shortcut').link = true,
      );
      await page.tap(find.textContaining('A link to somewhere else'));
      expect(page.host.place.value, '');
      expect(find.byTooltip('More for shortcut'), findsNothing);
    });

    testWidgets('an odd name can be fetched and not changed', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          home.put('con', bytes: [1]).bad = true;
          home.put('caf?', bytes: [1])
            ..bad = true
            ..lost = true;
        },
      );
      final noted = find.textContaining('A name that not every computer can');
      expect(noted, findsNWidgets(2));
      // What is said of them takes no more room than another row has.
      final rows = find.descendant(
        of: find.byType(ListView).last,
        matching: find.byType(ListTile),
      );
      final apart =
          tester.getTopLeft(rows.at(1)).dy - tester.getTopLeft(rows.at(0)).dy;
      expect(tester.getSize(rows.at(0)).height, apart);
      expect(find.byTooltip('More for caf?'), findsNothing);
      await page.tap(find.byTooltip('More for con'));
      expect(find.text('Rename'), findsNothing);
      await page.tap('Download');
      expect(page.host.saved.single.$1, 'con');
    });

    testWidgets('what is gone says so, with a way on', (tester) async {
      final page = await open(
        tester,
        at: const AtFile('Family', 'trip/gone.txt'),
        before: files,
      );
      expect(find.text('Not here'), findsOneWidget);
      await page.tap('To its folder');
      expect(page.host.place.value, 'in/Family/trip');
      page.host.go('in/Family/nowhere');
      await tester.pumpAndSettle();
      await page.tap('To the places');
      expect(page.host.place.value, '');
      page.host.go('in/Elsewhere');
      await tester.pumpAndSettle();
      expect(find.text('Not here'), findsOneWidget);
    });

    testWidgets('an address of a folder as a file leads to the folder', (
      tester,
    ) async {
      final page = await open(
        tester,
        at: const AtFile('Family', 'trip'),
        before: files,
      );
      expect(page.host.place.value, 'in/Family/trip');
    });

    testWidgets('coming back to the page looks again', (tester) async {
      final page = await open(tester, before: files);
      page.home.asked.clear();
      page.host.seen.value = false;
      page.home.places.add(FakePlace('Music', kind: 'music'));
      page.host.seen.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Music'), findsOneWidget);
    });

    testWidgets('in the order the person wants, and the other way round', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      bool ticked(String what) => tester
          .widget<CheckedPopupMenuItem<VoidCallback>>(
            find.ancestor(
              of: find.text(what),
              matching: find.byType(CheckedPopupMenuItem<VoidCallback>),
            ),
          )
          .checked;
      double at(String name) => tester.getTopLeft(find.text(name)).dy;
      await page.tap(find.byTooltip('Order'));
      await page.tap('Size');
      expect(at('10.txt'), lessThan(at('2.txt')), reason: 'the largest first');
      await page.tap(find.byTooltip('Order'));
      expect(ticked('Size'), isTrue);
      expect(ticked('The other way round'), isFalse);
      await page.tap('The other way round');
      expect(at('2.txt'), lessThan(at('10.txt')));
      await page.tap(find.byTooltip('Order'));
      expect(ticked('The other way round'), isTrue);
    });

    testWidgets('thousands are drawn only where they are seen', (tester) async {
      await open(
        tester,
        before: (home) {
          for (var i = 0; i < 3000; i++) {
            home.put('$i.txt', bytes: []);
          }
        },
      );
      expect(find.byType(ListTile).evaluate().length, lessThan(60));
    });
  });

  group('a file', () {
    testWidgets('that is a picture is shown, a large one once asked for', (
      tester,
    ) async {
      final page = await open(
        tester,
        at: const AtFile('Family', 'big.png'),
        before: (home) {
          files(home);
          home.put('big.png', bytes: List.filled(5 << 20, 0));
        },
      );
      expect(page.home.asked.where((a) => a.startsWith('get')), isEmpty);
      expect(find.text('Show it (5.0 MB)'), findsOneWidget);

      page.host.go('at/Family/trip/day 1/a.jpg');
      final waits = find.byType(CircularProgressIndicator);
      await tester.pump();
      await tester.pump();
      expect(waits, findsOneWidget);
      // It is decoded outside the test's own time.
      for (var i = 0; i < 100 && waits.evaluate().isNotEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byType(RawImage), findsOneWidget);
      expect(find.bySemanticsLabel('a.jpg'), findsWidgets);
    });

    testWidgets('of words shows the first of them', (tester) async {
      final page = await open(
        tester,
        at: const AtFile('Family', 'long.txt'),
        before: (home) => home
          ..put('long.txt', bytes: utf8.encode('word ' * 20000))
          ..put('odd.txt', bytes: [65, 0, 66]),
      );
      expect(find.text('Only its beginning is shown.'), findsOneWidget);
      final read = find.semantics.byLabel(RegExp('word word'));
      expect(read, findsOne, reason: 'to a screen reader it is no field');
      page.host.go('at/Family/odd.txt');
      await tester.pumpAndSettle();
      expect(find.text('This cannot be shown here.'), findsOneWidget);
    });

    testWidgets('changed elsewhere is shown as it is now', (tester) async {
      final page = await open(
        tester,
        size: three,
        at: const AtFile('Family', 'trip/notes.txt'),
        before: files,
      );
      page.home.put('trip/notes.txt', bytes: utf8.encode('Bring tea.'));
      await page.tap(find.byTooltip('Load again'));
      expect(find.text('Bring tea.'), findsOneWidget);
    });

    testWidgets('is downloaded with what was pressed', (tester) async {
      final page = await open(
        tester,
        at: const AtFile('Family', '10.txt'),
        before: files,
      );
      await page.tap('Download');
      expect(page.host.saved.single.$3, [1, 2, 3]);
      expect(find.text('Downloaded'), findsOneWidget);
      await page.tap('Clear');
      expect(find.text('Downloaded'), findsNothing);
    });
  });

  group('changed', () {
    testWidgets('a new folder', (tester) async {
      final page = await open(tester, before: files);
      await page.tap(find.byTooltip('New folder'));
      await page.name('Trip');
      await page.tap('Make');
      expect(
        find.text('There is something of this name there already.'),
        findsOneWidget,
        reason: 'it is said where it can be mended',
      );
      await page.name('Summer');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Summer'), findsOneWidget);
    });

    testWidgets('a new name, whose ending stays unless it is meant', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      await page.choose('10.txt', 'Rename');
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.selection.textInside('10.txt'), '10');
      await page.name('ten.txt');
      await page.tap(find.widgetWithText(FilledButton, 'Rename'));
      expect(find.text('ten.txt'), findsOneWidget);
      expect(find.text('10.txt'), findsNothing);
    });

    testWidgets('a file renamed where it is open stays open', (tester) async {
      final page = await open(
        tester,
        at: const AtFile('Family', 'trip/notes.txt'),
        before: files,
      );
      await page.tap('Rename');
      await page.name('list.txt');
      await page.tap(find.widgetWithText(FilledButton, 'Rename'));
      expect(page.host.place.value, 'at/Family/trip/list.txt');
      expect(find.text('Bring water.'), findsOneWidget);
    });

    testWidgets('moved to another folder, and not into itself', (tester) async {
      final page = await open(tester, before: files);
      await page.choose('trip', 'Move');
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('trip')),
        findsNothing,
      );
      await page.tap('Cancel');
      await page.choose('10.txt', 'Move');
      final here = find.widgetWithText(FilledButton, 'Move here');
      expect(tester.widget<FilledButton>(here).onPressed, isNull);
      await page.tap(find.descendant(of: dialog, matching: find.text('trip')));
      await page.tap(find.byTooltip('Up to Family'));
      await page.tap(find.descendant(of: dialog, matching: find.text('trip')));
      await page.tap(here);
      expect(find.text('10.txt'), findsNothing);
      expect(page.home.at('trip/10.txt'), isNotNull);
    });

    testWidgets('removed without asking, and put back', (tester) async {
      final page = await open(tester, before: files);
      await page.choose('10.txt', 'Remove');
      expect(find.text('10.txt is in the trash.'), findsOneWidget);
      expect(find.text('10.txt'), findsNothing);
      await page.tap('Put back');
      expect(find.text('10.txt'), findsOneWidget);
      expect(find.text('10.txt is back where it was.'), findsOneWidget);
    });

    testWidgets('while its menu is open and the rows move', (tester) async {
      final page = await open(
        tester,
        before: (home) => files(home..holds = true),
      );
      page.host.picks = [file('1.txt')];
      await page.tap(find.byTooltip('Send files'));
      await page.tap(find.byTooltip('More for 10.txt'));
      final before = tester.getTopLeft(find.text('10.txt')).dy;
      unawaited(page.home.sending.single.release());
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('10.txt')).dy, greaterThan(before));
      await page.tap('Remove');
      expect(page.home.at('10.txt'), isNull);
      expect(find.text('10.txt is in the trash.'), findsOneWidget);
    });

    testWidgets('elsewhere meanwhile: it is said, and nothing is done', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      page.home.put('10.txt', bytes: List.filled(2048, 0));
      await page.choose('10.txt', 'Remove');
      expect(find.textContaining('changed somewhere else'), findsOneWidget);
      expect(find.text('3 B'), findsOneWidget, reason: 'not loaded unasked');
      await page.tap('Load again');
      expect(find.text('2.0 KB'), findsOneWidget);
      expect(page.home.at('10.txt'), isNotNull);
    });

    testWidgets('the trash gives back what was removed', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          files(home);
          home.page = 2;
        },
      );
      for (final name in ['10.txt', '2.txt', 'trip']) {
        await page.choose(name, 'Remove');
      }
      await page.tap(find.byTooltip('Trash'));
      expect(page.host.place.value, 'trash/Family');
      expect(find.text('10.txt'), findsNothing, reason: 'on the next page');
      await page.tap('Earlier ones');
      expect(
        find.text('3 B · was in Family · removed 2026-12-02 00:00'),
        findsOneWidget,
      );
      await page.tap(
        find.descendant(
          of: find.byType(ListTile).last,
          matching: find.text('Put back'),
        ),
      );
      expect(page.home.at('10.txt'), isNotNull);
      await page.tap(find.byTooltip('Family'));
      expect(find.text('10.txt'), findsOneWidget);
    });
  });

  group('sent', () {
    testWidgets('files that are picked arrive in the folder', (tester) async {
      final page = await open(tester, before: files);
      page.host.picks = [file('new.txt'), file('10.txt')];
      await page.tap(find.byTooltip('Send files'));
      expect(find.text('new.txt'), findsNWidgets(2));
      expect(find.text('Sent'), findsOneWidget);
      expect(
        find.textContaining('There is a file of this name already: 3 B'),
        findsOneWidget,
      );
      await page.tap('Skip');
      expect(find.text('Skip'), findsNothing);
    });

    testWidgets('several whose names are taken are answered at once', (
      tester,
    ) async {
      final page = await open(tester, before: files);
      page.host.picks = [
        file('2.txt', [7]),
        file('10.txt', [7]),
      ];
      await page.tap(find.byTooltip('Send files'));
      expect(find.text('For all 2:'), findsOneWidget);
      await page.tap(find.text('Replace').first);
      expect(page.home.at('2.txt')!.bytes, [7]);
      expect(page.home.at('10.txt')!.bytes, [7]);
    });

    testWidgets('files let go over the page go where it says', (tester) async {
      final page = await open(
        tester,
        at: const InFolder('Family', 'trip'),
        before: files,
      );
      page.host.dragged.value = true;
      await tester.pump();
      expect(find.text('Let go to send to trip'), findsOneWidget);
      page.host.drop([file('new.txt')]);
      await tester.pumpAndSettle();
      expect(find.text('Let go to send to trip'), findsNothing);
      expect(page.home.at('trip/new.txt'), isNotNull);
      await page.tap('day 1');
      page.host.drop([file('other.txt')]);
      await tester.pumpAndSettle();
      expect(page.home.at('trip/day 1/other.txt'), isNotNull);
    });

    testWidgets('whoever went elsewhere is told once they are there', (
      tester,
    ) async {
      final page = await open(
        tester,
        at: const InFolder('Family', 'trip'),
        before: (home) => files(home..holds = true),
      );
      page.host.picks = [file('new.txt')];
      await page.tap(find.byTooltip('Send files'));
      expect(page.app.loses, isTrue);
      expect(await page.app.settle(), isFalse);
      page.host.seen.value = false;
      unawaited(page.home.sending.single.release());
      await tester.pumpAndSettle();
      final notice = page.host.notices.values.single;
      expect(notice.body, '1 file arrived.');
      expect(notice.place, 'in/Family/trip');
      expect(page.app.loses, isFalse);
    });
  });

  testWidgets('in Chinese', (tester) async {
    final page = await open(tester, locale: const Locale('zh'), before: files);
    expect(find.byTooltip('上传文件'), findsOneWidget);
    await page.tap(find.byTooltip('10.txt 的更多操作'));
    await page.tap('删除');
    expect(find.text('10.txt 已放进回收站。'), findsOneWidget);
  });

  testWidgets('a screen reader reads the places, then the folder', (
    tester,
  ) async {
    await open(tester, before: files);
    final read = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        if (node.label.isNotEmpty) node.label.split('\n').first,
    ];
    expect(read.indexOf('Films'), lessThan(read.indexOf('trip')));
    expect(read, containsAllInOrder(['Drive', 'Family', 'Films', 'trip']));
    expect(
      tester.getSemantics(find.text('trip')),
      isSemantics(isButton: true, hint: 'Folder', hasTapAction: true),
    );
  });

  testWidgets('it runs as a program by itself', (tester) async {
    await tester.pumpWidget(const DriveAlone());
    await tester.pumpAndSettle();
    expect(find.text('list.txt'), findsWidgets);
    // And stops with it.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}

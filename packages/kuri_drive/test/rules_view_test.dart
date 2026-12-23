// The owners' page as an owner has it before them: which folders are shared,
// sharing another, and what it says when that does not go as it was meant.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/owners.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_theme.dart';

import 'fake_rules.dart';

const offline = BackendError('unreachable', offline: true);

class Page {
  Page(this.tester, this.home);
  final WidgetTester tester;
  final FakeRules home;

  Future<void> tap(Object what) async {
    final found = switch (what) {
      final Finder finder => finder,
      final String words => find.text(words),
      _ => throw ArgumentError(what),
    };
    await tester.ensureVisible(found);
    await tester.pumpAndSettle();
    await tester.tap(found);
    await tester.pumpAndSettle();
  }

  /// Chooses [what] of what [label] has.
  Future<void> choose(String label, String what) async {
    await tap(
      find.byWidgetPredicate(
        (w) => w is InputDecorator && w.decoration.labelText == label,
      ),
    );
    await tester.tap(find.text(what).last);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );

  Future<void> type(String text, {String label = 'Name', int at = 0}) async {
    final found = field(label).at(at);
    await tester.ensureVisible(found);
    await tester.enterText(found, text);
    await tester.pump();
  }

  /// What was sent last with [method].
  Said sent(String method) => home.args[home.asked.lastIndexOf(method)];
}

Future<Page> open(
  WidgetTester tester, {
  FakeRules? home,
  Size size = const Size(900, 1000),
  Locale locale = const Locale('en'),
  double text = 1,
  Map<String, String>? persons,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final drive = home ?? FakeRules();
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
      home: Scaffold(
        body: RulesView(backend: drive, persons: persons),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return Page(tester, drive);
}

Finder saying(String words) => find.textContaining(words);

void main() {
  testWidgets('a folder is shared, for the owners alone until more is said', (
    tester,
  ) async {
    final page = await open(tester);
    expect(find.text('No folder is shared yet'), findsOneWidget);
    await page.tap('Share a folder');
    // The only root there is, at once.
    expect(find.text('/srv'), findsOneWidget);
    await page.tap('photos');
    expect(find.text('/srv/photos'), findsOneWidget);
    await page.tap('Share this folder');

    expect(page.home.asked, isNot(contains('add_place')));
    await page.type('Pictures');
    await page.tap('Share it');
    expect(page.sent('add_place'), {
      'root': '/srv',
      'dir': 'photos',
      'name': 'Pictures',
      'kind': 'files',
      'read': {'group': 'owners'},
    });
    expect(find.text('Pictures is shared.'), findsOneWidget);
    expect(find.text('Pictures'), findsOneWidget);
    expect(find.text('/srv/photos'), findsOneWidget);
    expect(find.text('May look: Owners'), findsOneWidget);
    expect(find.text('May change: Owners'), findsOneWidget);
  });

  testWidgets('a folder is chosen for something else than sharing it', (
    tester,
  ) async {
    final home = FakeRules()
      ..share('Scans')
      ..share('Family 2026', dir: 'family/2026');
    final picked = <String>[];
    var back = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: WabTheme.materialTheme(lightTheme: true),
        home: Scaffold(
          body: FolderPicker(
            backend: home,
            onPicked: picked.add,
            onBack: () => back++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final page = Page(tester, home);
    expect(find.text('Shared as Scans'), findsOneWidget);
    expect(find.textContaining('it holds a folder that is shared'), findsOne);
    await page.tap('Choose this folder');
    expect(picked, isEmpty, reason: 'it holds two that are shared');
    await page.tap('photos');
    await page.tap('2026');
    await page.tap('Choose this folder');
    expect(picked, ['/srv/photos/2026']);
    expect(home.asked, isNot(contains('add_place')));
    await page.tap(find.byTooltip('Up to /srv/photos'));
    await page.tap(find.byTooltip('Up to /srv'));
    await page.tap(find.byTooltip('Back'));
    expect(back, 1);

    // Its refusal to whoever is no owner is not that of a disk.
    home.trouble = const BackendError('read_only');
    await page.tap('photos');
    expect(find.textContaining('Only an owner'), findsOneWidget);
  });

  testWidgets('the way through the folders says which can be shared', (
    tester,
  ) async {
    final home = FakeRules()
      ..share('Family 2026', dir: 'family/2026')
      ..share('Scans')
      ..bad['/srv'] = 'caf\u{fffd}';
    final page = await open(tester, home: home);
    await page.tap('Share a folder');
    bool shares() =>
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Share this folder'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed !=
        null;
    expect(shares(), isFalse, reason: 'it holds two that are shared');
    expect(saying('cannot be shared as a whole'), findsOneWidget);
    expect(find.text('Shared as Scans'), findsOneWidget);
    expect(find.text('Its name cannot be used here'), findsOneWidget);
    // Neither is a way in.
    final asked = home.asked.length;
    await page.tap('scans');
    await page.tap('caf\u{fffd}');
    expect(home.asked, hasLength(asked));

    expect(find.text('Not as a whole: look inside'), findsOneWidget);
    await page.tap('family');
    expect(shares(), isFalse);
    expect(find.text('Shared as Family 2026'), findsOneWidget);

    await page.tap(find.byTooltip('Up to /srv'));
    await page.tap('photos');
    expect(shares(), isTrue);
    await page.tap('2026');
    expect(find.text('There is no folder in this one.'), findsOneWidget);
    expect(shares(), isTrue);
    await page.tap('Share this folder');
    // And back to where it was picked.
    await page.tap(find.byTooltip('Back'));
    expect(find.text('/srv/photos/2026'), findsOneWidget);
    await page.tap(find.byTooltip('Up to /srv/photos'));
    await page.tap(find.byTooltip('Up to /srv'));
    await page.tap(find.byTooltip('Back'));
    expect(find.text('Shared folders'), findsOneWidget);
  });

  testWidgets('of two disks one is chosen first, and folders come in pages', (
    tester,
  ) async {
    final home = FakeRules()
      ..page = 2
      ..folders['/media'] = {'a', 'b', 'c', 'd', 'e'};
    final page = await open(tester, home: home);
    await page.tap('Share a folder');
    expect(find.text('Which folder?'), findsOneWidget);
    await page.tap('/media');
    expect(find.text('b'), findsOneWidget);
    expect(find.text('c'), findsNothing);
    await page.tap('More');
    await page.tap('More');
    expect(find.text('a'), findsOneWidget);
    expect(find.text('e'), findsOneWidget);
    expect(find.text('More'), findsNothing);
    await page.tap(find.byTooltip('Which folder?'));
    expect(find.text('/srv'), findsOneWidget);
  });

  testWidgets('an answer that comes once one went on is not shown', (
    tester,
  ) async {
    final page = await open(tester);
    await page.tap('Share a folder');
    final slow = Completer<void>();
    page.home.gate = slow.future;
    await tester.tap(find.text('family'));
    await tester.pump();
    page.home.gate = null;
    await tester.tap(find.byTooltip('Up to /srv'));
    await tester.pumpAndSettle();
    expect(find.text('photos'), findsOneWidget);
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text('photos'), findsOneWidget);
    expect(find.text('2026'), findsNothing);
  });

  testWidgets('a whole disk that is shared says so, and no more', (
    tester,
  ) async {
    final home = FakeRules()
      ..folders['/films'] = {'old'}
      ..share('Films', root: '/films', dir: '');
    final page = await open(tester, home: home);
    await page.tap('Share a folder');
    await page.tap('/films');
    expect(find.text('Shared as Films'), findsOneWidget);
    expect(find.text('Share this folder'), findsNothing);
    expect(saying('There is no folder'), findsNothing);
    await page.tap(find.byTooltip('Which folder?'));
    await page.tap('/srv');
    expect(find.text('Share this folder'), findsOneWidget);
    expect(find.text('photos'), findsOneWidget);
  });

  testWidgets('a person is chosen where it is known who lives in the home', (
    tester,
  ) async {
    final home = FakeRules()..share('Family');
    final page = await open(
      tester,
      home: home,
      persons: {'ana': 'Ana', 'bo': 'bo'},
    );
    await page.tap('Family');
    // One field for who may look, and one for who may change.
    expect(page.field('And this person'), findsNothing);
    Future<void> pick(String who) async {
      await page.tap(find.text('Choose').first);
      await tester.tap(find.text(who).last);
      await tester.pumpAndSettle();
    }

    await pick('Ana (ana)');
    expect(find.widgetWithText(InputChip, 'Ana'), findsOneWidget);
    await pick('bo');
    expect(find.text('Everyone in the home is named already.'), findsOneWidget);
    await page.tap('Save');
    expect(page.sent('change_place'), {
      'place': 'p1',
      'tag': 't1',
      'read': {
        'group': 'owners',
        'persons': ['ana', 'bo'],
      },
    });
    expect(find.text('May look: Owners, Ana, bo'), findsOneWidget);
  });

  testWidgets('one who is named and left is told apart', (tester) async {
    final home = FakeRules()..share('Family');
    var page = await open(tester, home: home);
    await page.tap('Family');
    await page.type('cy', label: 'And this person');
    await page.tap('Save');
    await tester.pumpWidget(const SizedBox());
    page = await open(tester, home: home, persons: {'ana': 'Ana'});
    await page.tap('Family');
    expect(
      find.widgetWithText(InputChip, 'cy (not in the home)'),
      findsOneWidget,
    );
  });

  testWidgets('who may look and change is changed, and nothing else is sent', (
    tester,
  ) async {
    final page = await open(tester, home: FakeRules()..share('Family'));
    await page.tap('Family');
    await page.choose('Who may look', 'Everyone');
    await page.choose('Who may change it', 'Adults');
    // Everyone needs no names; adults may have some besides.
    expect(page.field('And this person'), findsOneWidget);
    await page.type(' bo ', label: 'And this person');
    await page.tap('Add');
    expect(find.byType(InputChip), findsOneWidget);
    // Once is enough.
    await page.type('bo', label: 'And this person');
    await page.tap('Add');
    expect(find.byType(InputChip), findsOneWidget);
    // Typed and not added is meant all the same.
    await page.type('cy', label: 'And this person');
    await page.tap('Save');
    expect(page.sent('change_place'), {
      'place': 'p1',
      'tag': 't1',
      'read': {'group': 'everyone'},
      'write': {
        'group': 'adults',
        'persons': ['bo', 'cy'],
      },
    });
    expect(find.text('Family is changed.'), findsOneWidget);
    expect(find.text('May look: Everyone'), findsOneWidget);
    expect(find.text('May change: Adults, bo, cy'), findsOneWidget);

    await page.tap('Family');
    await page.tap(find.byTooltip('Take out bo'));
    await page.tap('Save');
    expect(page.sent('change_place'), {
      'place': 'p1',
      'tag': 't2',
      'write': {
        'group': 'adults',
        'persons': ['cy'],
      },
    });

    await page.tap('Family');
    await page.choose('Who may change it', 'Nobody');
    expect(find.byType(InputChip), findsNothing);
    expect(page.field('And this person'), findsNothing);
    expect(saying('by the owners too'), findsOneWidget);
    await page.tap('Save');
    expect(page.sent('change_place')['write'], {'group': 'nobody'});

    // Saved as it was, nothing is sent.
    final asked = page.home.asked.length;
    await page.tap('Family');
    await page.tap('Save');
    expect(page.home.asked, hasLength(asked));
    expect(find.text('Shared folders'), findsOneWidget);
  });

  testWidgets('one of their own for each: said before, and for good', (
    tester,
  ) async {
    final page = await open(tester);
    await page.tap('Share a folder');
    await page.tap('home');
    await page.tap('Share this folder');
    expect(saying('not even an owner'), findsOneWidget);
    expect(find.text('Who may look'), findsOneWidget);
    await page.tap('Give each person a folder of their own in it');
    expect(find.text('Who may look'), findsNothing);
    await page.choose('Who has one', 'Everyone');
    await page.choose('Who may change what is in theirs', 'Everyone');
    await page.tap('Share it');
    expect(page.sent('add_place'), {
      'root': '/srv',
      'dir': 'home',
      'name': 'home',
      'kind': 'files',
      'each': true,
      'read': {'group': 'everyone'},
      'write': {'group': 'everyone'},
    });
    expect(find.text('Have a folder in it: Everyone'), findsOneWidget);

    await page.tap('home');
    expect(find.byType(Checkbox), findsNothing);
    expect(saying('cannot be changed'), findsOneWidget);
    expect(find.text('A folder of their own for each person'), findsOneWidget);
  });

  testWidgets('a disk that takes no change', (tester) async {
    final home = FakeRules()
      ..fixed.add('/media')
      ..folders['/media'] = {'films', 'series'};
    final page = await open(tester, home: home);
    Future<void> pick(String name) async {
      await page.tap('Share a folder');
      await page.tap('/media');
      await page.tap(name);
      await page.tap('Share this folder');
    }

    // Nothing said of who may change it, nobody does.
    await pick('films');
    await page.choose('What is in it', 'Films and video');
    await page.tap('Share it');
    expect(find.text('films is shared.'), findsOneWidget);
    expect(find.text('May change: Nobody'), findsOneWidget);
    await page.tap('films');
    expect(find.text('Nobody: its disk takes no change.'), findsOneWidget);
    expect(find.text('Who may change it'), findsOneWidget);
    await page.tap(find.byTooltip('Back'));

    await pick('series');
    await page.choose('Who may change it', 'Adults');
    await page.tap('Share it');
    expect(saying('takes no change, so nobody can be let'), findsOneWidget);
    await page.choose('Who may change it', 'Nobody');
    await page.tap('Share it');
    expect(find.text('series is shared.'), findsOneWidget);
  });

  testWidgets('one that nobody can open says why', (tester) async {
    const why = 'the folder "games" in /srv is not there';
    final page = await open(
      tester,
      home: FakeRules()..share('Games', closed: why),
    );
    expect(find.text('Nobody can open it now: $why'), findsOneWidget);
    await page.tap('Games');
    expect(find.text('Nobody can open it now: $why'), findsOneWidget);
  });

  testWidgets('sharing stops once it is meant, and the files stay', (
    tester,
  ) async {
    final page = await open(tester, home: FakeRules()..share('Family'));
    await page.tap('Family');
    await page.tap('Stop sharing');
    expect(saying('stay where they are'), findsOneWidget);
    await page.tap('Cancel');
    expect(page.home.places, hasLength(1));
    await page.tap('Stop sharing');
    await page.tap(find.widgetWithText(FilledButton, 'Stop sharing'));
    expect(page.sent('remove_place'), {'place': 'p1', 'tag': 't1'});
    expect(find.text('Family is no longer shared.'), findsOneWidget);
    expect(find.text('No folder is shared yet'), findsOneWidget);
  });

  testWidgets('of two owners at once, one is told and sees how it is', (
    tester,
  ) async {
    final home = FakeRules()..share('Family');
    final page = await open(tester, home: home);
    await page.tap('Family');
    home.elsewhere('Family', {
      'read': {'group': 'everyone'},
    });
    await page.type('Us');
    await page.tap('Save');
    expect(saying('Another owner changed it meanwhile'), findsOneWidget);
    expect(home.places.single['name'], 'Family');
    expect(find.text('Everyone'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Family'), findsOneWidget);
    // Now that it was seen, it is changed.
    await page.type('Us');
    await page.tap('Save');
    expect(home.places.single, containsPair('name', 'Us'));
    expect(home.places.single, containsPair('read', {'group': 'everyone'}));

    // Nor can it be read how it is.
    await page.tap('Us');
    home.elsewhere('Us', {'kind': 'music'});
    home
      ..trouble = offline
      ..troubled = {'all_places'};
    await page.type('We');
    await page.tap('Save');
    expect(saying('how it is now could not be read'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'We'), findsOneWidget);
    home.trouble = null;
    await page.tap('Save');
    expect(saying('This is how it is now'), findsOneWidget);
    await page.tap(find.byTooltip('Back'));

    await page.tap('Us');
    home.places.clear();
    await page.type('We');
    await page.tap('Save');
    expect(saying('stopped sharing it meanwhile'), findsOneWidget);
    expect(find.text('No folder is shared yet'), findsOneWidget);
  });

  testWidgets('a change whose answer was lost is looked for', (tester) async {
    final home = FakeRules();
    final page = await open(tester, home: home);
    await page.tap('Share a folder');
    await page.tap('scans');
    await page.tap('Share this folder');
    home.loses = true;
    await page.tap('Share it');
    expect(find.text('scans is shared.'), findsOneWidget);

    // Nor can it be looked for: nobody knows.
    await page.tap('scans');
    await page.type('Papers');
    home.trouble = offline;
    await page.tap('Save');
    expect(saying('It may have been done all the same'), findsOneWidget);
    home.trouble = null;
    await page.tap('Save');
    expect(find.text('Papers is changed.'), findsOneWidget);

    // It was done, and only then the way was lost.
    await page.tap('Papers');
    await page.type('Letters');
    home
      ..loses = true
      ..trouble = offline
      ..troubled = {'all_places'};
    await page.tap('Save');
    expect(home.places.single['name'], 'Letters');
    expect(saying('It may have been done all the same'), findsOneWidget);
    home.trouble = null;
    await page.tap('Save');
    expect(find.text('Letters is changed.'), findsOneWidget);
  });

  testWidgets('a change that never got there was not made', (tester) async {
    final home = FakeRules()..share('Family');
    final page = await open(tester, home: home);
    await page.tap('Family');
    await page.type('Us');
    home
      ..trouble = offline
      ..troubled = {'change_place'};
    await page.tap('Save');
    expect(saying('nothing was changed'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Us'), findsOneWidget);
    home.trouble = null;
    await page.tap('Save');
    expect(find.text('Us is changed.'), findsOneWidget);
  });

  testWidgets('it is asked for once, however often it is pressed', (
    tester,
  ) async {
    final home = FakeRules()..share('Family');
    final page = await open(tester, home: home);
    await page.tap('Family');
    await page.type('Us');
    final slow = Completer<void>();
    home.gate = slow.future;
    for (var k = 0; k < 2; k++) {
      await tester.tap(find.text('Save'));
      await tester.pump();
    }
    await tester.tap(find.text('Stop sharing'));
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);
    slow.complete();
    await tester.pumpAndSettle();
    expect(home.asked.where((m) => m == 'change_place'), hasLength(1));
    expect(find.text('Us is changed.'), findsOneWidget);
  });

  testWidgets('shared the time before, and refused now for that', (
    tester,
  ) async {
    final home = FakeRules();
    final page = await open(tester, home: home);
    await page.tap('Share a folder');
    await page.tap('scans');
    await page.tap('Share this folder');
    await page.type('Papers');
    home
      ..loses = true
      ..trouble = offline
      ..troubled = {'all_places'};
    await page.tap('Share it');
    expect(saying('It may have been done all the same'), findsOneWidget);
    home.trouble = null;
    await page.tap('Share it');
    expect(home.places, hasLength(1));
    expect(find.text('Papers is shared.'), findsOneWidget);
  });

  testWidgets('a name another folder has, or none, is not taken', (
    tester,
  ) async {
    final page = await open(tester, home: FakeRules()..share('Family'));
    await page.tap('Share a folder');
    await page.tap('photos');
    await page.tap('Share this folder');
    await page.type('  ');
    await page.tap('Share it');
    expect(find.text('It needs a name.'), findsOneWidget);
    expect(page.home.asked, isNot(contains('add_place')));
    await page.type('family');
    await page.tap('Share it');
    expect(saying('Another folder may have it'), findsOneWidget);
    expect(saying('another place is named "family"'), findsOneWidget);
    expect(page.home.places, hasLength(1));
  });

  testWidgets('shared by another owner while it was picked', (tester) async {
    final home = FakeRules();
    final page = await open(tester, home: home);
    await page.tap('Share a folder');
    await page.tap('photos');
    home.share('Pictures', dir: 'photos');
    await page.tap('Share this folder');
    await page.tap('Share it');
    expect(saying('cannot be shared: it is, holds or is in'), findsOneWidget);
    expect(saying('inside "Pictures"'), findsOneWidget);
  });

  testWidgets('what was chosen is not left without a word', (tester) async {
    final page = await open(tester, home: FakeRules()..share('Family'));
    await page.tap('Family');
    await page.type('Us');
    await page.tap(find.byTooltip('Back'));
    await page.tap('Stay');
    expect(find.widgetWithText(TextField, 'Us'), findsOneWidget);
    await page.tap(find.byTooltip('Back'));
    await page.tap('Leave');
    expect(find.text('Shared folders'), findsOneWidget);
    expect(page.home.asked, isNot(contains('change_place')));
  });

  testWidgets('a group this page does not know is shown and never sent', (
    tester,
  ) async {
    final page = await open(
      tester,
      home: FakeRules()
        ..share(
          'Family',
          read: {
            'group': 'guests',
            'persons': ['bo'],
          },
        ),
    );
    const other = 'A group this page does not know';
    expect(find.text('May look: $other, bo'), findsOneWidget);
    await page.tap('Family');
    expect(find.text(other), findsOneWidget);
    expect(find.byTooltip('Take out bo'), findsNothing);
    await page.type('Us');
    await page.tap('Save');
    expect(page.sent('change_place'), {
      'place': 'p1',
      'tag': 't1',
      'name': 'Us',
    });
  });

  for (final (code, words) in [
    ('read_only', 'Only an owner decides'),
    ('denied', 'pairing does not include the drive'),
    ('not_ready', 'The drive does not run yet'),
    ('unavailable', 'can\'t be reached'),
  ]) {
    testWidgets('$code: the page says what is missing', (tester) async {
      final home = FakeRules()..trouble = BackendError(code);
      final page = await open(tester, home: home);
      expect(saying(words), findsOneWidget);
      expect(find.text('Share a folder'), findsNothing);
      if (code == 'read_only') return;
      home.trouble = null;
      await page.tap('Try again');
      expect(find.text('Share a folder'), findsOneWidget);
    });
  }

  testWidgets('a list from before stays, with a word that it is', (
    tester,
  ) async {
    final home = FakeRules()..share('Family');
    final page = await open(tester, home: home);
    home.trouble = offline;
    await page.tap(find.byTooltip('Look again'));
    expect(find.text('Family'), findsOneWidget);
    expect(saying('can\'t be reached'), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('zh')]) {
    testWidgets('$locale: every screen on a phone, in letters twice as large', (
      tester,
    ) async {
      final home = FakeRules()
        ..folders['/srv']!.add('a folder with quite a long name of its own')
        ..share(
          'Family',
          each: true,
          read: {
            'group': 'adults',
            'persons': ['bo', 'cy', 'a person with a long name'],
          },
          closed: 'the folder "family" in /srv is not there',
        );
      final page = await open(
        tester,
        home: home,
        size: const Size(390, 800),
        locale: locale,
        text: 2,
      );
      final zh = locale.languageCode == 'zh';
      await page.tap('Family');
      expect(tester.takeException(), isNull);
      await page.tap(find.byTooltip(zh ? '返回' : 'Back'));
      await page.tap(zh ? '共享文件夹' : 'Share a folder');
      await tester.scrollUntilVisible(
        find.text('photos'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await page.tap('photos');
      expect(tester.takeException(), isNull);
      await page.tap(zh ? '共享这个文件夹' : 'Share this folder');
      await page.tap(zh ? '共享' : 'Share it');
      expect(home.places, hasLength(2));
      expect(tester.takeException(), isNull);
    });
  }
}

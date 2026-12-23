// The owners' page as an owner has it before them.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_library/owners.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_theme.dart';

import 'fake_owners.dart';

class Page {
  Page(this.tester, this.home);
  final WidgetTester tester;
  final FakeOwners home;

  Finder _find(Object what) => what is Finder ? what : find.text('$what');

  Future<void> tap(Object what) async {
    await tester.ensureVisible(_find(what));
    await tester.pumpAndSettle();
    await tester.tap(_find(what));
    await tester.pumpAndSettle();
  }

  /// Presses [what] while something goes on that never rests.
  Future<void> press(Object what) async {
    await tester.tap(_find(what));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Finder choice(String label, {String? of}) {
    final field = find.byWidgetPredicate(
      (w) => w is InputDecorator && w.decoration.labelText == label,
    );
    return of == null
        ? field
        : find.descendant(of: find.byKey(ValueKey(of)), matching: field);
  }

  Future<void> choose(Finder choice, String what) async {
    await tap(choice);
    await tester.tap(find.text(what).last);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);
}

Future<Page> open(
  WidgetTester tester,
  FakeOwners home, {
  FolderChoice? folders,
  Size size = const Size(900, 1400),
  String language = 'en',
  double text = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: WabTheme.materialTheme(lightTheme: true),
      locale: Locale(language),
      supportedLocales: const [Locale('en'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(
        body: LibrariesView(backend: home, folders: folders),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return Page(tester, home);
}

const rate = 'Give a rating to the books that have none';

Finder saying(String words) => find.textContaining(words);

void main() {
  testWidgets('a library is made of a folder, for adults until more is said', (
    tester,
  ) async {
    final hold = Completer<void>();
    final home = FakeOwners()..holds['add_library'] = hold.future;
    final page = await open(
      tester,
      home,
      folders: ({required onPicked, required onBack}) => TextButton(
        onPressed: () => onPicked('/srv/books/Novels'),
        child: const Text('that one'),
      ),
    );
    expect(find.text('No library yet'), findsOneWidget);
    await page.tap('Make a library');
    await page.tap('Choose');
    await page.tap('that one');
    // Called as its folder is, unless it is called something else.
    expect(find.text('/srv/books/Novels'), findsOneWidget);
    expect(find.text('Novels'), findsOneWidget);
    await page.press('Make it');
    expect(saying('Making Novels'), findsOneWidget);
    // It goes on, and no other is begun.
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(
              of: find.text('Make a library'),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNull,
    );
    hold.complete();
    await tester.pumpAndSettle();
    expect(home.sent('add_library'), {
      'name': 'Novels',
      'folder': '/srv/books/Novels',
    });
    expect(find.text('Novels is made, for adults to read.'), findsOneWidget);
    expect(find.text('Adults'), findsOneWidget);
    expect(saying('Making'), findsNothing);
  });

  testWidgets('without the drive its path is typed, and has to be whole', (
    tester,
  ) async {
    final home = FakeOwners();
    final page = await open(tester, home);
    await page.tap('Make a library');
    expect(find.text('Choose'), findsNothing);
    await page.tap('Make it');
    expect(saying('A name of 1 to 100'), findsOneWidget);
    expect(saying('A whole path is needed'), findsOneWidget);
    await tester.enterText(page.field('Folder'), 'books/novels');
    await tester.enterText(page.field('Name'), ' Novels ');
    await page.tap('Make it');
    expect(home.asked, isNot(contains('add_library')));
    await tester.enterText(page.field('Folder'), '/srv/novels');
    await page.tap('Make it');
    expect(home.sent('add_library'), {
      'name': 'Novels',
      'folder': '/srv/novels',
    });
  });

  testWidgets('a name the person wrote is not replaced by a folder\'s', (
    tester,
  ) async {
    var path = '/srv/books/a';
    final page = await open(
      tester,
      FakeOwners(),
      folders: ({required onPicked, required onBack}) => Column(
        children: [
          TextButton(
            onPressed: () => onPicked(path),
            child: const Text('that one'),
          ),
          TextButton(onPressed: onBack, child: const Text('none')),
        ],
      ),
    );
    await page.tap('Make a library');
    await page.tap('Choose');
    await page.tap('that one');
    path = '/srv/books/b';
    await page.tap('Choose');
    await page.tap('that one');
    expect(find.text('b'), findsOneWidget);
    await tester.enterText(page.field('Name'), 'Mine');
    path = '/srv/books/c';
    await page.tap('Choose');
    await page.tap('that one');
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('/srv/books/c'), findsOneWidget);
    await page.tap('Choose');
    await page.tap('none');
    expect(find.text('/srv/books/c'), findsOneWidget);
  });

  testWidgets('one that was not made says why, and can be changed', (
    tester,
  ) async {
    final home = FakeOwners()..library('Comics', folder: '/srv/comics');
    final page = await open(tester, home);
    Future<void> make(String name) async {
      await page.tap('Make a library');
      await tester.enterText(page.field('Folder'), '/srv/books/x');
      await tester.enterText(page.field('Name'), name);
      await page.tap('Make it');
    }

    await make('Comics');
    expect(find.text('Comics was not made'), findsOneWidget);
    expect(saying('Another library has this name'), findsOneWidget);
    await page.tap('Change it');
    expect(find.text('/srv/books/x'), findsOneWidget);
    await tester.enterText(page.field('Name'), 'More comics');
    await page.tap('Make it');
    expect(home.libraries.keys, ['Comics', 'More comics']);
    expect(saying('was not made'), findsNothing);

    home.refuses['add_library'] = const BackendError(
      'not_apart',
      message: '/srv/books/x is a folder the drive shares, as "Books"',
    );
    await make('Third');
    expect(saying('the drive shares, as "Books"'), findsOneWidget);
    await page.tap('Leave it');
    expect(saying('was not made'), findsNothing);

    // Nobody knows: the same one can be asked for again.
    home.refuses['add_library'] = lost;
    await make('Fourth');
    expect(saying('It may still be made'), findsOneWidget);
    home.refuses.clear();
    await page.tap('Try again');
    expect(home.libraries, contains('Fourth'));
    expect(saying('was not made'), findsNothing);
  });

  testWidgets('who reads a library is what the home says', (tester) async {
    final home = FakeOwners()
      ..library('Comics')
      ..library('Tales', readers: 'everyone');
    final page = await open(tester, home);
    await page.choose(page.choice('Who reads it', of: 'Comics'), 'Everyone');
    expect(home.sent('set_rules'), {
      'libraries': [
        {'name': 'Comics', 'readers': 'everyone'},
      ],
    });
    expect(home.libraries['Comics']!.readers, 'everyone');

    home.refuses['set_rules'] = const BackendError(
      'storage',
      message: 'the disk is full',
    );
    // It shows how it is, not what was chosen, also when the same goes wrong
    // for the second time.
    for (final name in ['Tales', 'Comics', 'Comics']) {
      final readers = page.choice('Who reads it', of: name);
      await page.choose(readers, 'Nobody');
      expect(saying('the disk is full'), findsOneWidget);
      Finder shown(String text) =>
          find.descendant(of: readers, matching: find.text(text)).hitTestable();
      expect(shown('Everyone'), findsOneWidget);
      expect(shown('Nobody'), findsNothing);
    }
  });

  testWidgets('a library called as something else here is its own', (
    tester,
  ) async {
    final home = FakeOwners()
      ..library('limit')
      ..library('unrated');
    final page = await open(tester, home);
    home.refuses['set_rules'] = const BackendError('storage');
    for (final name in ['limit', 'unrated']) {
      await page.choose(page.choice('Who reads it', of: name), 'Nobody');
      expect(saying('could not be reached'), findsOneWidget);
    }
  });

  testWidgets('the folders go away while one is chosen', (tester) async {
    final home = FakeOwners();
    Widget folders({required onPicked, required onBack}) =>
        const Text('the folders');
    final page = await open(tester, home, folders: folders);
    await page.tap('Make a library');
    await page.tap('Choose');
    expect(find.text('the folders'), findsOneWidget);
    await open(tester, home);
    await tester.enterText(page.field('Folder'), '/srv/no');
    await open(tester, home, folders: folders);
    expect(find.text('the folders'), findsNothing);
    expect(find.text('/srv/no'), findsOneWidget);
  });

  testWidgets('one that is gone says so until nobody is to read it', (
    tester,
  ) async {
    final home = FakeOwners()..library('Attic', gone: true);
    final page = await open(tester, home);
    expect(saying('This library is not there any more'), findsOneWidget);
    await page.choose(page.choice('Who reads it'), 'Nobody');
    expect(find.text('Attic'), findsNothing);
  });

  testWidgets('what is kept from a minor', (tester) async {
    final home = FakeOwners()..library('Comics', readers: 'everyone');
    final page = await open(tester, home);
    await page.choose(page.choice('Rated no higher than'), 'Teen');
    expect(home.minorRating, 8);
    await page.tap('Books with no rating too');
    expect(home.sent('set_rules'), {'minor_unrated': true});
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    home.refuses['set_rules'] = lost;
    await page.tap('Books with no rating too');
    expect(saying('It may have been done all the same'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });

  testWidgets('a limit below every rating, and one that is not known', (
    tester,
  ) async {
    await open(tester, FakeOwners()..minorRating = 0);
    expect(find.text('Nothing that is rated'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(tester, FakeOwners()..minorRating = 5);
    expect(find.text('Rating 5'), findsOneWidget);
  });

  testWidgets('a book is rated and leaves the list', (tester) async {
    final home = FakeOwners()
      ..library('Comics', readers: 'everyone')
      ..unrated(52);
    final page = await open(tester, home);
    await page.tap(rate);
    expect(find.text('Comics · Everyone'), findsWidgets);
    Finder rating(int id) => page.choice('Rating').hitTestable().at(id - 1);
    await page.choose(rating(1), 'Teen');
    expect(home.rated, {1: 8});
    expect(find.text('Book 1: Teen'), findsOneWidget);
    expect(find.text('Book 1'), findsNothing);

    home.refuses['rate'] = const BackendError('storage');
    for (var k = 0; k < 2; k++) {
      await page.choose(rating(1), 'Teen');
      expect(saying('could not be reached'), findsOneWidget);
      expect(find.text('Book 2'), findsOneWidget);
      expect(find.text('Teen').hitTestable(), findsNothing);
    }
    home.refuses.clear();
    await page.choose(rating(1), 'Everyone');
    expect(home.rated, {1: 8, 2: 3});

    await tester.scrollUntilVisible(find.text('More'), 400);
    await page.tap('More');
    await tester.scrollUntilVisible(find.text('Book 52'), 400);
    expect(find.text('More'), findsNothing);
  });

  testWidgets('one that is not rated leaves the others as they are', (
    tester,
  ) async {
    final hold = Completer<void>();
    final home = FakeOwners()
      ..library('Comics')
      ..unrated(2)
      ..holds['rate'] = hold.future;
    final page = await open(tester, home);
    await page.tap(rate);
    await page.press(page.choice('Rating').first);
    await page.press(find.text('Teen').last);
    // The other's menu is open when the first is refused.
    await page.press(page.choice('Rating').last);
    expect(find.text('Early Childhood').hitTestable(), findsOneWidget);
    home.refuses['rate'] = const BackendError('storage');
    hold.complete();
    await tester.pumpAndSettle();
    expect(saying('could not be reached'), findsOneWidget);
    expect(find.text('Early Childhood').hitTestable(), findsOneWidget);
    home.refuses.clear();
    await tester.tap(find.text('Everyone').last);
    await tester.pumpAndSettle();
    expect(home.rated, {2: 3});
  });

  testWidgets('a list that could not be read again says so, and misses none', (
    tester,
  ) async {
    final home = FakeOwners()
      ..library('Comics')
      ..unrated(60);
    final page = await open(tester, home);
    await page.tap(rate);
    home.loses.add('rate');
    await page.choose(page.choice('Rating').hitTestable().first, 'Teen');
    expect(saying('look here again'), findsOneWidget);
    home.refuses['unrated'] = lost;
    await page.tap(find.byTooltip('Look again'));
    expect(find.text('The library can\'t be reached right now.'), findsOne);
    expect(saying('look here again'), findsOneWidget);
    home.refuses.clear();
    await tester.scrollUntilVisible(find.text('More'), 400);
    await page.tap('More');
    await tester.scrollUntilVisible(find.text('Book 51'), -200);
    expect(find.text('Book 51'), findsOneWidget);
  });

  testWidgets('every book is rated', (tester) async {
    final home = FakeOwners()
      ..library('Comics')
      ..unrated(1);
    final page = await open(tester, home);
    await page.tap(rate);
    await page.choose(page.choice('Rating'), 'Teen');
    expect(find.text('Every book has a rating'), findsOneWidget);
    await page.tap(find.byTooltip('Back'));
    expect(find.text('Libraries'), findsOneWidget);
  });

  testWidgets('what cannot be read says so, and is read again', (tester) async {
    final home = FakeOwners()..refuses['rules'] = lost;
    final page = await open(tester, home);
    expect(find.text('The library can\'t be reached right now.'), findsOne);
    home.refuses.clear();
    await page.tap('Try again');
    expect(find.text('No library yet'), findsOne);
    // What is shown is from before.
    home.refuses['rules'] = lost;
    await page.tap(find.byTooltip('Look again'));
    expect(find.text('The library can\'t be reached right now.'), findsOne);
    expect(find.text('No library yet'), findsOne);
  });

  testWidgets('someone who is no owner is told', (tester) async {
    await open(
      tester,
      FakeOwners()..refuses['rules'] = const BackendError('read_only'),
    );
    expect(saying('Only an owner decides'), findsOneWidget);
    expect(find.text('Make a library'), findsNothing);
  });

  for (final language in ['en', 'zh']) {
    testWidgets('on a small phone with large letters, in $language', (
      tester,
    ) async {
      final home = FakeOwners()
        ..library('Comics', readers: 'everyone')
        ..library('Attic', gone: true)
        ..unrated(3);
      final page = await open(
        tester,
        home,
        size: const Size(320, 568),
        text: 2,
        language: language,
      );
      expect(tester.takeException(), isNull);
      await page.tap(find.byIcon(Icons.add));
      expect(tester.takeException(), isNull);
      await page.tap(find.byIcon(Icons.arrow_back));
      await tester.scrollUntilVisible(find.byIcon(Icons.chevron_right), 200);
      await page.tap(find.byIcon(Icons.chevron_right));
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Book 3'), 200);
      expect(tester.takeException(), isNull);
    });
  }
}

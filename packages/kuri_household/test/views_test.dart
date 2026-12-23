// The owners' pages of the household, as they use them.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_household/kuri_household.dart';
import 'package:kuri_household/src/code.dart';
import 'package:kuri_household/src/household.dart' show Role;
import 'package:kuri_shell/kuri_shell.dart';

import 'fake_home.dart';

const lost = BackendError('unreachable', offline: true);

/// One of the pages on a home, and what a person does there.
class Page {
  Page(this.tester, this.home) : household = Household(home);
  final WidgetTester tester;
  final FakeHome home;
  final Household household;

  Future<void> show(
    Widget Function(Household household) view, {
    Size size = const Size(900, 1400),
    double text = 1,
    String language = 'en',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(household.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: view(household)),
      ),
    );
    household.shown = true;
    await settle();
  }

  Future<void> people({
    Size size = const Size(900, 1400),
    double text = 1,
    String? device,
  }) => show(
    (h) => PeopleView(household: h, device: device),
    size: size,
    text: text,
  );

  Future<void> services() => show((h) => ServicesView(household: h));

  /// Ends it while something is outstanding, which goes on being read.
  void close() => household.shown = false;

  Future<void> settle() async {
    for (var k = 0; k < 6; k++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> press(Object what) async {
    final found = what is Finder ? what : find.text(what as String);
    await tester.ensureVisible(found);
    await tester.pump();
    await tester.tap(found);
    await settle();
  }

  /// Goes down a list, which has built no more than is seen of it.
  Future<void> downTo(Finder what) async {
    await tester.scrollUntilVisible(
      what,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await settle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);
  Finder toggle(String label) => find.widgetWithText(SwitchListTile, label);
  bool on(String label) => tester.widget<SwitchListTile>(toggle(label)).value;
  bool free(String label) =>
      tester.widget<SwitchListTile>(toggle(label)).onChanged != null;

  /// The button of a question asked, not the one that asked it.
  Finder answer(String text) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, text),
  );
}

void main() {
  testWidgets('everyone is listed, by what they are called', (tester) async {
    final page = Page(tester, family());
    await page.people();
    expect(find.text('Ana Sørensen'), findsOne);
    expect(find.text('ana, Owner'), findsOne);
    expect(find.text('Adult'), findsOne);
    expect(find.text('Under age'), findsOne);
    expect(find.text('No device yet'), findsOne);
    expect(find.text('Not done yet'), findsNothing);
  });

  testWidgets('someone added is under age unless it is said', (tester) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('Add a person');
    await tester.enterText(page.field('Their name for the home'), 'Di');
    await page.press('Add');
    expect(find.textContaining('Only a to z'), findsOne);
    await tester.enterText(page.field('Their name for the home'), 'bo');
    await page.press('Add');
    expect(find.text('Someone in the home has this name.'), findsOne);
    expect(page.home.changes, isEmpty);

    await tester.enterText(page.field('Their name for the home'), 'di');
    await tester.enterText(page.field('What people call them'), '小迪');
    await page.press('Add');
    final [(added, person), (called, display)] = page.home.changes;
    expect(added, 'add_person');
    expect(person, {'person': 'di', 'minor': true, 'owner': false});
    expect(called, 'set_display');
    expect(display, {'name': 'di', 'display': '小迪'});
    // Then their own page, to pair a device and give them something.
    expect(find.text('小迪'), findsOne);
    expect(page.on('Under age'), isTrue);
    expect(find.text('Agents'), findsNothing);
  });

  testWidgets('added, but not what they are called: it is said', (
    tester,
  ) async {
    final page = Page(tester, family());
    page.home.refuses['set_display'] = const BackendError('storage');
    await page.people();
    await page.press('Add a person');
    await tester.enterText(page.field('Their name for the home'), 'di');
    await tester.enterText(page.field('What people call them'), 'Di');
    await page.press('Add');
    expect(find.textContaining('The person is added.'), findsOne);
    expect(find.text('Pair a device'), findsOne);
  });

  testWidgets('a change whose answer was lost is looked for, not repeated', (
    tester,
  ) async {
    final page = Page(tester, family());
    page.home.loses['add_person'] = const BackendError('unanswered');
    await page.people();
    await page.press('Add a person');
    await tester.enterText(page.field('Their name for the home'), 'di');
    await page.press('Add');
    expect(page.home.changes, hasLength(1));
    expect(find.text('Pair a device'), findsOne);
  });

  testWidgets('one that is not there after no answer may still come', (
    tester,
  ) async {
    final page = Page(tester, family());
    page.home.refuses['add_person'] = lost;
    await page.people();
    await page.press('Add a person');
    await tester.enterText(page.field('Their name for the home'), 'di');
    await page.press('Add');
    expect(page.home.changes, hasLength(1));
    expect(find.textContaining('It may have been done all the same'), findsOne);
  });

  testWidgets('who is an owner, and who is under age', (tester) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('bo');
    await page.press(page.toggle('Owner of the home'));
    expect(find.text('Make bo an owner?'), findsOne);
    await page.press('Cancel');
    expect(page.home.changes, isEmpty);
    await page.press(page.toggle('Owner of the home'));
    await page.press(page.answer('Yes'));
    expect(
      page.home.changes.single,
      ('set_owner', {'person': 'bo', 'owner': true}).matches,
    );
    expect(page.on('Owner of the home'), isTrue);
    // An owner is an adult.
    expect(page.free('Under age'), isFalse);
    expect(find.text('An owner uses everything the home runs.'), findsOne);
    expect(find.text('Kept if they stop being an owner: Files.'), findsOne);
    await page.press(find.byTooltip('Back'));

    await page.press('cy');
    expect(page.free('Owner of the home'), isFalse);
    // It opens things to them, so it asks as well.
    final before = page.home.changes.length;
    await page.press(page.toggle('Under age'));
    expect(find.text('Say that cy is an adult?'), findsOne);
    await page.press('Cancel');
    expect(page.home.changes, hasLength(before));
    expect(page.on('Under age'), isTrue);
    await page.press(page.toggle('Under age'));
    await page.press(page.answer('Yes'));
    expect(
      page.home.changes.last,
      ('set_minor', {'person': 'cy', 'minor': false}).matches,
    );
    expect(find.text('Agents'), findsOne);
  });

  testWidgets('someone with agents is not made a minor before they are gone', (
    tester,
  ) async {
    final home = family()
      ..persons[1]['agents'] = [
        {'agent': 'helper'},
      ];
    final page = Page(tester, home);
    await page.people();
    await page.press('bo');
    expect(page.free('Under age'), isFalse);
    expect(find.textContaining('They have agents of their own'), findsOne);
    await page.press(find.byTooltip('Remove helper'));
    await page.press(page.answer('Remove'));
    await page.press(page.toggle('Under age'));
    expect(find.text('Say that bo is under age?'), findsOne);
    await page.press(page.answer('Yes'));
    expect(page.on('Under age'), isTrue);
    expect([for (final a in home.changes) a.$1], ['remove_agent', 'set_minor']);
  });

  testWidgets('a refusal is said beside what was pressed', (tester) async {
    final page = Page(tester, family());
    page.home.refuses['set_owner'] = const BackendError('last_owner');
    await page.people();
    await page.press('Ana Sørensen');
    await page.press(page.toggle('Owner of the home'));
    await page.press(page.answer('Yes'));
    expect(find.textContaining('They are the last owner'), findsOne);
    expect(page.on('Owner of the home'), isTrue);
  });

  testWidgets('a service is given, and taken back once it is sure', (
    tester,
  ) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('bo');
    // Neither what the home does not run, nor what is for owners alone.
    expect(page.toggle('Chat'), findsNothing);
    expect(page.toggle('Assistant'), findsNothing);
    await page.press(page.toggle('Library'));
    await page.press(page.toggle('Files'));
    expect(find.text('Take Files back from bo?'), findsOne);
    await page.press(page.answer('Take back'));
    final [(give, given), (take, taken)] = page.home.changes;
    expect((give, take), ('give', 'take_back'));
    expect(given, {'person': 'bo', 'service': 'library'});
    expect(taken, {'person': 'bo', 'service': 'drive'});
    expect((page.on('Library'), page.on('Files')), (true, false));
  });

  testWidgets('a phone is paired by a code, and seen to come', (tester) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('cy');
    await page.press('Pair a device');
    // Neither a setup page nor a program is for someone under age.
    expect(find.byType(RadioListTile<Role>), findsNWidgets(2));
    await page.press('Make it');
    final code = tester.widget<Code>(find.byType(Code));
    expect(code.text, 'KURI-LINK:SECRET1');
    expect(find.textContaining('SECRET'), findsNothing);
    expect(find.text('Good until 9:30 AM.'), findsOne);
    expect(find.text('Waiting for the device…'), findsOne);

    page.home.redeem('cy', 'cc' * 32);
    await tester.pump(const Duration(seconds: 2));
    await page.settle();
    expect(find.text('It is paired.'), findsOne);
    expect(find.byType(Code), findsNothing);
    await page.press('Done');
    expect(find.text('The app'), findsOne);
    expect(find.text('c' * 10), findsOne);

    // Nothing is outstanding, and nothing more is asked.
    await tester.pump(const Duration(minutes: 5));
    final asked = page.home.asked.length;
    await tester.pump(const Duration(minutes: 5));
    expect(page.home.asked, hasLength(asked));
  });

  testWidgets('a browser is paired by a link, at the address chosen', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final page = Page(tester, family());
    await page.people();
    await page.press('bo');
    await page.press('Pair a device');
    await page.press('The everyday page');
    await page.press(find.byType(DropdownButtonFormField<String>));
    await page.press(find.text('https://pub.home').last);
    await page.press('Make it');
    expect(page.home.changes.single.$2, {
      'person': 'bo',
      'role': 'page',
      'origin': 'https://pub.home',
    });
    await page.press('Copy the link');
    expect(copied, 'https://pub.home/#KURI-LINK:SECRET1');

    // The same browser as before, by the key it kept.
    page.home.person('bo')['devices'] = <Object?>[];
    page.home.redeem('bo', 'bb' * 32);
    await tester.pump(const Duration(seconds: 2));
    await page.settle();
    expect(find.text('It is paired.'), findsOne);
  });

  testWidgets('a ticket is taken back, there and later', (tester) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('bo');
    await page.press('Pair a device');
    await page.press('Make it');
    await page.press('Take it back');
    expect(page.home.changes.last.$1, 'withdraw');
    expect(find.text('Waiting to be paired'), findsNothing);

    await page.press('Pair a device');
    await page.press('Make it');
    await page.press(find.byTooltip('Back'));
    expect(find.text('Waiting to be paired'), findsOne);
    // It is out, and shown no more.
    expect(find.byType(Code), findsNothing);
    await page.press(find.byTooltip('Take back the ticket: The app'));
    expect(page.home.changes.last, ('withdraw', {'ticket': 't2'}).matches);
    expect(find.text('Waiting to be paired'), findsNothing);
  });

  testWidgets('a ticket whose answer was lost is not made twice', (
    tester,
  ) async {
    final page = Page(tester, family());
    page.home.loses['pair'] = lost;
    await page.people();
    await page.press('bo');
    await page.press('Pair a device');
    await page.press('Make it');
    expect(page.home.changes, hasLength(1));
    expect(find.textContaining('If a ticket was made nobody has it'), findsOne);
    expect(find.byType(Code), findsNothing);
    page.close();
  });

  testWidgets('a program is given its ticket, and an agent its own', (
    tester,
  ) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('Ana Sørensen');
    await page.press('Add an agent');
    await tester.enterText(page.field('Its name for the home'), 'helper');
    await tester.enterText(page.field('What people call it'), "Ana's helper");
    await page.press(page.answer('Add'));
    expect(find.text("Ana's helper"), findsOne);
    await page.press(find.byTooltip("Pair the program of Ana's helper"));
    await page.press('Make it');
    expect(
      page.home.changes.last,
      ('pair', {'person': 'ana', 'role': 'agent', 'agent': 'helper'}).matches,
    );
    expect(find.text('Give this to the program.'), findsOne);
    expect(find.byType(Code), findsNothing);
    expect(find.text('Copy the ticket'), findsOne);
    page.close();
  });

  testWidgets('this browser is told apart, and what no longer works is said', (
    tester,
  ) async {
    final page = Page(tester, family());
    await page.people(device: 'aa' * 32);
    await page.press('Ana Sørensen');
    expect(find.text('This browser'), findsOne);
    await page.press(find.byTooltip('Unpair The setup page'));
    expect(find.textContaining('the browser you are using'), findsOne);
    await page.press('Cancel');
    await page.press(find.byTooltip('Back'));
    await page.press('bo');
    expect(find.text('This browser'), findsNothing);
    expect(find.textContaining('It can use nothing'), findsOne);
    await page.press(find.byTooltip('Unpair The everyday page'));
    await page.press(page.answer('Unpair'));
    expect(page.home.changes.single, ('unpair', {'device': 'bb' * 32}).matches);
  });

  testWidgets('someone is removed once it is sure', (tester) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('cy');
    await page.press('Remove from the home');
    expect(find.textContaining('This cannot be taken back.'), findsOne);
    await page.press(page.answer('Remove'));
    expect(
      page.home.changes.single,
      ('remove_person', {'person': 'cy'}).matches,
    );
    expect(find.text('cy is no longer in the home.'), findsOne);
    expect(find.text('Add a person'), findsOne);
  });

  testWidgets('another owner removes the person looked at', (tester) async {
    final page = Page(tester, family());
    await page.people();
    await page.press('cy');
    page.home.persons.removeLast();
    unawaited(page.household.read());
    await page.settle();
    expect(find.text('This person was removed meanwhile.'), findsOne);
    await page.press(find.byTooltip('Back'));
    expect(find.text('Add a person'), findsOne);
  });

  testWidgets('what is not done yet is said, until it is', (tester) async {
    final home = family()
      ..done = 8
      ..waiting = [
        {'number': 9, 'service': 'library', 'to': 'forget', 'person': 'ana'},
        {
          'number': 9,
          'service': 'drive',
          'to': 'start',
          'why': '/srv/drive: no such folder',
        },
      ];
    final page = Page(tester, home);
    await page.people();
    expect(find.text('Library has yet to forget Ana Sørensen'), findsOne);
    expect(find.text('Files has yet to start'), findsOne);
    expect(find.text('/srv/drive: no such folder'), findsOne);
    home
      ..done = null
      ..waiting = [];
    await tester.pump(const Duration(seconds: 15));
    await page.settle();
    expect(find.text('Not done yet'), findsNothing);
  });

  testWidgets('a page not looked at asks nothing', (tester) async {
    final page = Page(tester, family()..done = 8);
    await page.people();
    page.household.shown = false;
    final asked = page.home.asked.length;
    await tester.pump(const Duration(minutes: 2));
    expect(page.home.asked, hasLength(asked));
  });

  testWidgets('a service is started, and one that cannot start says why', (
    tester,
  ) async {
    final page = Page(tester, family());
    final hold = Completer<void>();
    page.home.holds['add_service'] = hold.future;
    await page.services();
    expect(find.text('For owners alone'), findsOne);
    await page.press(find.widgetWithText(FilledButton, 'Add'));
    expect(find.textContaining('This may take a minute'), findsOne);
    page.home.refuses['add_service'] = const BackendError(
      'not_started',
      message: '/srv/chat: is not there',
    );
    hold.complete();
    await page.settle();
    expect(
      find.text(
        'It could not start, and was not added: /srv/chat: is not there',
      ),
      findsOne,
    );
    page.home
      ..refuses.clear()
      ..holds.clear();
    await page.press(find.widgetWithText(FilledButton, 'Add'));
    expect(find.text('Not in the home'), findsNothing);
    expect(find.textContaining('for the owners until you give'), findsOne);
  });

  testWidgets('one that runs leads to what an owner says of it', (
    tester,
  ) async {
    final page = Page(tester, family());
    page.home.services.firstWhere((s) => s['service'] == 'library')['runs'] =
        false;
    final went = <String>[];
    await page.show(
      (h) => ServicesView(
        household: h,
        next: {
          'drive': () => went.add('drive'),
          'library': () => went.add('library'),
        },
      ),
    );
    // Only of one that runs, and only where there is something to say.
    expect(find.text('Say what is in it, and who reads it'), findsNothing);
    await page.press('Say which folders, and for whom');
    expect(went, ['drive']);
    // It was removed, and has yet to stop.
    page.home.services.firstWhere((s) => s['service'] == 'drive')['added'] =
        false;
    await page.press(find.byTooltip('Look again'));
    expect(find.text('Say which folders, and for whom'), findsNothing);
  });

  testWidgets('what one needs is said, and read on until it has it', (
    tester,
  ) async {
    final page = Page(tester, family());
    void needs((String, String)? what) => page.home.services
      ..removeWhere((s) => s['service'] == 'library')
      ..add(service('library', needs: what));
    needs(('library', 'no folder is a library yet'));
    await page.services();
    expect(find.textContaining('nothing in it yet'), findsOne);
    expect(find.text('no folder is a library yet'), findsNothing);
    // It was made on another page.
    needs(null);
    await tester.pump(const Duration(seconds: 90));
    await page.settle();
    expect(find.textContaining('nothing in it yet'), findsNothing);
    final asked = page.home.asked.length;
    await tester.pump(const Duration(seconds: 90));
    await tester.pump(const Duration(seconds: 90));
    expect(page.home.asked, hasLength(asked), reason: 'nothing is waited for');

    for (final (what, text) in [
      ('server', 'does not answer yet'),
      ('admin', 'set up by someone else'),
      ('disk', 'needs something before'),
    ]) {
      needs((what, 'more of $what'));
      await page.press(find.byTooltip('Look again'));
      expect(find.textContaining(text), findsOne);
      expect(find.text('more of $what'), findsOne);
    }
    page.close();
  });

  testWidgets('a service is stopped once it is sure', (tester) async {
    final page = Page(tester, family());
    await page.services();
    final drive = find.widgetWithText(ListTile, 'Files');
    await page.press(find.descendant(of: drive, matching: find.text('Remove')));
    expect(find.text('Stop running Files?'), findsOne);
    await page.press(page.answer('Remove'));
    expect(
      page.home.changes.single,
      ('remove_service', {'service': 'drive'}).matches,
    );
    expect(find.text('Not in the home'), findsNWidgets(2));
  });

  testWidgets('someone who is no owner, and a home without setup, are told', (
    tester,
  ) async {
    final page = Page(tester, family());
    page.home.refuses['household'] = const BackendError('not_owner');
    await page.people();
    expect(find.text('Only an owner can do this.'), findsOne);
    page.home.refuses['household'] = const BackendError(
      'unavailable',
      offline: true,
    );
    unawaited(page.household.read());
    await page.settle();
    expect(find.textContaining('does not run now'), findsOne);
    page.home.refuses.clear();
    await page.press('Try again');
    expect(find.text('Ana Sørensen'), findsOne);
  });

  testWidgets(
    'a home that lets this page in a moment later is seen by itself',
    (tester) async {
      final page = Page(tester, family());
      page.home.refuses['household'] = const BackendError('denied');
      await page.people();
      expect(find.textContaining('does not let this page do that'), findsOne);
      page.home.refuses.clear();
      await tester.pump(const Duration(seconds: 2));
      await page.settle();
      expect(find.text('Ana Sørensen'), findsOne);
    },
  );

  for (final language in ['en', 'zh']) {
    testWidgets('it fits a small phone with large text: $language', (
      tester,
    ) async {
      final home = family()
        ..done = 8
        ..waiting = [
          {'number': 9, 'service': 'library', 'to': 'forget', 'person': 'ana'},
        ]
        ..persons[0]['display'] = 'Ana ' * 16;
      final page = Page(tester, home);
      await page.show(
        (h) => PeopleView(household: h),
        language: language,
        size: const Size(320, 568),
        text: 2,
      );
      await page.downTo(find.byIcon(Icons.person_add_alt));
      await page.press(find.byIcon(Icons.person_add_alt));
      await page.press(find.byIcon(Icons.arrow_back));
      await page.downTo(find.byKey(const ValueKey('ana')));
      await page.press(find.byKey(const ValueKey('ana')));
      final pair = find.widgetWithIcon(OutlinedButton, Icons.add_link);
      await page.downTo(pair);
      await page.press(pair);
      await page.press(find.byType(FilledButton));
      expect(find.byType(Code), findsOne);
      expect(tester.takeException(), isNull);
      page.close();
    });
  }
}

extension on (String, Map<String, Object?>) {
  /// A change, by its method and its arguments.
  Matcher get matches => predicate<(String, Map<String, Object?>)>(
    (said) => said.$1 == $1 && equals($2).matches(said.$2, {}),
    '${$1} ${$2}',
  );
}

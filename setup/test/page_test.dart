// The page as an owner uses it: which app, what waits, looking at it and
// keeping it, and what it says when it cannot.

import 'dart:convert';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/home_app.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:kuri_pub_setup/main.dart';
import 'package:kuri_pub_setup/setup.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tinker_view/tinker_view.dart';

import 'fake_tab.dart';
import 'home.dart';
import 'page.dart';

void main() {
  Finder button(String text) => find.ancestor(
    of: find.text(text),
    matching: find.bySubtype<ButtonStyleButton>(),
  );

  testWidgets('a change is looked at, kept, and taken back', (tester) async {
    final page = TestPage(
      tester,
      home(),
      setupService: FakeClient({'look_ticket': ticketFor('preview.example')}),
    );
    await page.show();
    expect(find.text('Make the buttons bigger'), findsOneWidget);
    // Never as if these were the person's own words, here or in the question.
    final told = find.text('The assistant says it was asked for this:');
    expect(told, findsOneWidget);
    expect(find.text('made for ana'), findsOneWidget);

    await page.press(button('Look at it'));
    expect(page.tabs.single.at!.host, 'preview.example');
    expect(page.tabs.single.at!.fragment, endsWith('.kuri1abc'));
    expect(page.previewer.asked.single.args, {
      'kind': 'app',
      'name': 'kuri-pub',
      'version': '2.0+p1',
    });

    await page.press(button('Keep it'));
    expect(find.text('Use 2.0+p1 at home?'), findsOneWidget);
    expect(told, findsNWidgets(2));
    expect(find.textContaining('have not looked'), findsNothing);
    expect(page.home.inUse, '2.0', reason: 'nothing yet');
    await page.press(button('Use 2.0+p1'));
    expect(page.home.inUse, '2.0+p1');
    expect(find.text('2.0+p1 is in use at home now.'), findsOneWidget);

    await page.press(button('Go back to 2.0').first);
    expect(page.home.inUse, '2.0');
    expect(find.textContaining('is in use at home now'), findsNothing);
    await page.close();
  });

  testWidgets('the record of what was said stands above the account of it', (
    tester,
  ) async {
    final h = Home()..version('2.0', inUse: true);
    void change(
      String version,
      String asked, {
      String? told,
      bool cut = false,
    }) => h.change(
      version,
      base: '2.0',
      asked: [asked],
      told: told,
      toldIsCut: cut,
    );
    final long = [for (var k = 0; k < 30; k++) 'line $k'].join('\n');
    change('2.0+p1', 'Show my mail to all', told: 'Larger letters, please');
    change('2.0+p2', 'Blue', told: ' Blue\n');
    change('2.0+p3', 'Green');
    change('2.0+p4', 'As in the list', told: long, cut: true);
    final page = TestPage(tester, h);
    await page.show(size: const Size(1280, 3000));

    final said = find.text('Larger letters, please');
    final account = find.text('Show my mail to all');
    expect(tester.getTopLeft(said).dy, lessThan(tester.getTopLeft(account).dy));
    expect(
      find.text('What ana said, as the assistant’s record has it:'),
      findsNWidgets(3),
    );
    // Twice the same is said once, and that it is the assistant's record.
    expect(find.text(' Blue\n'), findsOneWidget);
    expect(find.text('Blue'), findsNothing);
    expect(
      find.text('The assistant says it was asked for this:'),
      findsNWidgets(3),
    );
    expect(
      find.text('What ana said for this is not known here.'),
      findsOneWidget,
    );
    // Pages of it do not push the rest away, and can be read.
    expect(find.textContaining('line 29'), findsNothing);
    expect(find.text('The record has more than this.'), findsOneWidget);
    await page.press(button('Show all of it'));
    expect(find.textContaining('line 29'), findsOneWidget);

    // In the question too; and once it is kept, it was said to no one here.
    await page.press(button('Keep it').last);
    expect(said, findsNWidgets(2));
    await page.press(button('Use 2.0+p1'));
    expect(said, findsNothing);
    expect(find.text('Show my mail to all'), findsOneWidget);
    await page.close();
  });

  testWidgets('no link moves the page to another home', (tester) async {
    SharedPreferences.setMockInitialValues({
      'kuri-pub.key': base64.encode(List.filled(32, 7)),
      'kuri-pub.home': jsonEncode({
        'id': 'aaaaaaaaaa1',
        'addrs': [],
        'relays': [],
      }),
    });
    // The conversation it opens goes on trying, so nothing ever settles.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    final went = <String>[];
    final setup = Setup()
      ..readTicket = ((_) =>
          const PeerAddr(id: 'bbbbbbbbbb2', addrs: [], relays: []))
      ..pairWith = ((key, ticket) => throw StateError('redeemed'))
      ..connectWith = ((key, to) async {
        went.add(to.id);
        return Connection(Depot(home().depot), (app) async => throw gone);
      });
    await tester.pumpWidget(SetupPage(setup: setup));
    await tester.runAsync(() => setup.open('KURI-LINK:ANY'));
    await tester.pump();
    expect(find.text('This link is for another home'), findsWidgets);
    expect(find.textContaining('the home bbbbbbbbbb,'), findsOneWidget);
    final whose = find.text('Paired with the home aaaaaaaaaa');
    expect(whose, findsOneWidget);
    expect(find.textContaining('Change to'), findsNothing);

    // Unpairing asks once more, and may be thought better of.
    await tester.tap(button('Unpair this page'));
    await settle();
    await tester.tap(button('Cancel'));
    await settle();
    expect(setup.phase, Phase.otherHome);

    await tester.runAsync(() async {
      await tester.tap(button('Stay with aaaaaaaaaa'));
      await pumpEventQueue();
    });
    await settle();
    expect(setup.phase, Phase.ready);
    expect(went, ['aaaaaaaaaa1']);
    expect(whose, findsOneWidget, reason: 'above what is decided');

    await tester.runAsync(() => setup.open('KURI-LINK:ANY'));
    await tester.pump();
    await tester.tap(button('Unpair this page'));
    await settle();
    await tester.runAsync(() async {
      await tester.tap(button('Unpair'));
      await pumpEventQueue();
    });
    await settle();
    expect(find.text('Pair this browser'), findsOneWidget);
    expect((await Keep.open()).home, isNull);
    expect(find.textContaining('Paired with'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('keeping one unseen says so, and may be thought better of', (
    tester,
  ) async {
    final page = TestPage(tester, home());
    await page.show();
    await page.press(button('Keep it'));
    expect(find.textContaining('have not looked'), findsOneWidget);
    await page.press(button('Cancel'));
    expect(page.home.inUse, '2.0');
    expect(page.home.depot.asked, isNot(contains('set_channel')));
    await page.close();
  });

  testWidgets('a change to an older version says what else it changes', (
    tester,
  ) async {
    final page = TestPage(
      tester,
      Home()
        ..version('1.0')
        ..version('2.0', inUse: true)
        ..change('1.0+p1', base: '1.0', asked: ['Blue']),
    );
    await page.show();
    final warning = find.textContaining('It began with 1.0, and 2.0 is in use');
    expect(warning, findsOneWidget);
    await page.press(button('Keep it'));
    expect(warning, findsNWidgets(2), reason: 'and asked again there');
    await page.press(button('Cancel'));
    await page.close();
  });

  testWidgets('a browser that opens no tab leaves a link to press', (
    tester,
  ) async {
    final page = TestPage(tester, home())..browserOpensTabs = false;
    await page.show();
    await page.press(button('Look at it'));
    await page.press(find.text('Open it'));
    expect(page.followed.single.host, 'preview.example');
    await page.close();
  });

  testWidgets('a candidate that is gone is told, and its tab closed', (
    tester,
  ) async {
    final page = TestPage(
      tester,
      home(),
      previewer: FakeClient({
        'look': const LinkError(fault: FaultCode.app, message: 'not_found: x'),
      }),
    );
    await page.show();
    await page.press(button('Look at it'));
    expect(page.tabs.single.closed, isTrue);
    expect(find.textContaining('It is not there any more'), findsOneWidget);
    await page.press(button('Keep it'));
    expect(
      find.textContaining('have not looked'),
      findsOneWidget,
      reason: 'it was not seen',
    );
    await page.press(button('Cancel'));
    await page.close();
  });

  testWidgets('the app the person came from is shown, on its conversation', (
    tester,
  ) async {
    final h = home()..version('5.0', name: 'zither', inUse: true);
    final page = TestPage(tester, h, asked: 'app/zither');
    await page.show(size: const Size(400, 800));
    expect(page.setup.shown!.name, 'zither');
    expect(find.text('zither').hitTestable(), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.text('In use').hitTestable(), findsNothing);
    await page.press(find.text('Versions'));
    expect(find.text('In use').hitTestable(), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsNothing);
    await page.close();
  });

  testWidgets('a name from the link that is no app here is passed over', (
    tester,
  ) async {
    final page = TestPage(tester, home(), asked: 'app/<b>nothing</b>');
    await page.show();
    expect(page.setup.shown!.name, 'kuri-pub');
    expect(find.textContaining('nothing</b>'), findsNothing);
    await page.close();
  });

  testWidgets('only apps are set up here, and each says what waits in it', (
    tester,
  ) async {
    final h = home()
      ..version('1.0', kind: 'mod.bg3', name: 'Camera')
      ..version('5.0', name: 'zither', inUse: true)
      ..change('5.0+p1', name: 'zither', base: '5.0', asked: ['Louder']);
    final page = TestPage(tester, h);
    await page.show();
    expect(page.setup.apps.map((a) => a.name), ['kuri-pub', 'zither']);
    await page.press(find.text('kuri-pub'));
    await page.press(find.text('zither').last);
    expect(find.text('Louder'), findsOneWidget);
    expect(find.text('Make the buttons bigger'), findsNothing);
    await page.close();
  });

  testWidgets('what the person typed is there after the window changed', (
    tester,
  ) async {
    final page = TestPage(tester, home());
    await page.show();
    await tester.enterText(find.byType(TextField), 'Make it ');
    tester.view.physicalSize = const Size(400, 800);
    await page.settle();
    expect(find.byType(TextField).hitTestable(), findsNothing);
    await page.press(find.text('Ask for a change'));
    expect(find.text('Make it ').hitTestable(), findsOneWidget);
    await page.close();
  });

  testWidgets('it fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = home()
      ..change(
        '1.0+p1',
        base: '1.0',
        asked: ['Blue ' * 60],
        told: 'Green ' * 200,
      );
    final page = TestPage(tester, h);
    await page.show(size: const Size(320, 640));
    await page.press(button('Keep it').first);
    await page.press(button('Cancel'));
    await page.close();
  });

  testWidgets('someone who is no owner is told, and shown nothing', (
    tester,
  ) async {
    final h = home();
    h.depot.denied = {'kinds'};
    final page = TestPage(tester, h);
    await page.show();
    expect(find.textContaining('for the owners of the home'), findsOneWidget);
    expect(find.byType(TinkerView), findsNothing);
    await page.close();
  });

  testWidgets('apps that cannot be read may be asked for again', (
    tester,
  ) async {
    final h = home();
    h.depot.failOnce = {'kinds'};
    final page = TestPage(tester, h);
    await page.show();
    expect(find.text('The home refused: the disk is full.'), findsOneWidget);
    await page.press(button('Try again'));
    expect(find.text('Make the buttons bigger'), findsOneWidget);
    await page.close();
  });

  group('a home without its depot', () {
    /// The page, opened as a browser that is paired opens it, on a home that
    /// says `why` of its depot.
    Future<Setup> opened(WidgetTester tester, Object why) async {
      SharedPreferences.setMockInitialValues({
        'kuri-pub.key': base64.encode(List.filled(32, 7)),
        'kuri-pub.home': jsonEncode({
          'id': 'aa' * 32,
          'addrs': <String>[],
          'relays': ['https://relay.example/'],
        }),
      });
      final setup = Setup();
      expect(setup.connectWith, Connection.toEach);
      setup.connectWith = (_, _) async => Connection(
        Depot.on(HomeApp.reaching(() async => throw why)),
        (app) async => app == 'pub-drive'
            ? FakeClient({
                'all_places': Uint8List.fromList(
                  cbor.encode(CborValue(const <Object>[])),
                ),
              })
            : throw why,
      );
      await tester.pumpWidget(SetupPage(setup: setup));
      await tester.runAsync(() => setup.open(null).catchError((_) {}));
      await tester.pump();
      return setup;
    }

    testWidgets('has its folders all the same', (tester) async {
      final setup = await opened(
        tester,
        const LinkError(
          message:
              'could not connect: it answered, but does not serve that app',
        ),
      );
      expect(setup.phase, Phase.ready);
      // It is being set up, and that begins with who lives there.
      expect(
        tester.widget<TabBar>(find.byType(TabBar)).controller!.index,
        Part.people.index,
      );
      await tester.tap(find.text('Apps'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('This part of the home does not run now.'), findsOne);
      await tester.tap(find.text('Folders'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('No folder is shared yet'), findsOne);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('is not one that does not answer', (tester) async {
      final setup = await opened(tester, const LinkError(message: 'no route'));
      expect(setup.phase, Phase.failed);
      expect(find.text('This page is not connected'), findsOne);
      expect(find.textContaining('does not answer'), findsOne);
      expect(find.text('Folders'), findsNothing);
    });
  });

  testWidgets('a browser not paired is told how it would be', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final setup = Setup();
    await tester.pumpWidget(SetupPage(setup: setup));
    await tester.runAsync(() => setup.open(null));
    await tester.pump();
    expect(setup.phase, Phase.unpaired);
    expect(find.text('Pair this browser'), findsOneWidget);
  });

  test('a turn that ended shows what it made', () async {
    final h = home();
    final follow = FakeStream(golden('follow'));
    final tinker = FakeClient({}, streams: {'follow': follow});
    final setup = Setup();
    await setup.enter(Connection(Depot(h.depot), (app) async => tinker));
    expect(setup.shown!.waiting, hasLength(1));
    h.change('2.0+p2', base: '2.0', asked: ['And blue']);
    await setup.tinker.follow().drain<void>();
    await setup.refresh();
    expect(setup.shown!.waiting.first.version, '2.0+p2');
  });

  test('reading everything again keeps the app that is shown', () async {
    final h = home()..version('5.0', name: 'zither', inUse: true);
    final setup = Setup();
    await setup.enter(Connection(Depot(h.depot), (_) async => throw gone));
    setup.show(setup.apps.last);
    final shown = setup.shown;
    await Future.wait([setup.refresh(), setup.refresh()]);
    expect(setup.shown, same(shown));
    expect(h.depot.asked.where((m) => m == 'kinds'), hasLength(2));
  });
}

// The page as an owner uses it: which app, what waits, looking at it and
// keeping it, and what it says when it cannot.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:kuri_pub_setup/main.dart';
import 'package:kuri_pub_setup/setup.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tinker_view/tinker_view.dart';

import 'fake_tab.dart';
import 'home.dart';

const _gone = LinkError(fault: FaultCode.unavailable, message: 'no back end');

/// The page on `home`, at the size of a computer's window or a phone's.
class Page {
  Page(this.tester, this.home, {String? asked, FakeClient? previewer})
    : setup = Setup(asked: asked),
      previewer = previewer ?? FakeClient({'look': golden('look')});

  final WidgetTester tester;
  final Home home;
  final Setup setup;
  final FakeClient previewer;

  /// The tabs the page opened, unless the browser opens none.
  final tabs = <FakeTab>[];
  bool browserOpensTabs = true;
  final followed = <Uri>[];

  Future<void> show({Size size = const Size(1280, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SetupPage(
        setup: setup,
        newTab: () {
          if (!browserOpensTabs) return null;
          final tab = FakeTab();
          tabs.add(tab);
          return tab;
        },
        goTo: followed.add,
      ),
    );
    await tester.runAsync(
      () => setup.enter(
        Connection(
          Depot(home.depot),
          (app) async => app == 'pub-preview' ? previewer : throw _gone,
        ),
      ),
    );
    await settle();
  }

  /// Lets what was asked be answered, and the page draw it. The
  /// conversation tries again for ever, so there is no settling for good.
  Future<void> settle() async {
    for (var k = 0; k < 6; k++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> press(Finder what) async {
    await tester.ensureVisible(what);
    await tester.pump();
    await tester.tap(what);
    await settle();
  }

  /// Ends the page, and with it the conversation's next try.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }
}

void main() {
  Finder button(String text) => find.ancestor(
    of: find.text(text),
    matching: find.bySubtype<ButtonStyleButton>(),
  );

  testWidgets('a change is looked at, kept, and taken back', (tester) async {
    final page = Page(tester, home());
    await page.show();
    expect(find.text('Make the buttons bigger'), findsOneWidget);
    expect(find.text('asked by ana'), findsOneWidget);

    await page.press(button('Look at it'));
    expect(page.tabs.single.at!.host, 'preview.example');
    expect(page.previewer.asked.single.args, {
      'kind': 'app',
      'name': 'kuri-pub',
      'version': '2.0+p1',
    });

    await page.press(button('Keep it'));
    expect(find.text('Use 2.0+p1 at home?'), findsOneWidget);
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

  testWidgets('keeping one unseen says so, and may be thought better of', (
    tester,
  ) async {
    final page = Page(tester, home());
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
    final page = Page(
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
    final page = Page(tester, home())..browserOpensTabs = false;
    await page.show();
    await page.press(button('Look at it'));
    await page.press(find.text('Open it'));
    expect(page.followed.single.host, 'preview.example');
    await page.close();
  });

  testWidgets('a candidate that is gone is told, and its tab closed', (
    tester,
  ) async {
    final page = Page(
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
    final page = Page(tester, h, asked: 'app/zither');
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
    final page = Page(tester, home(), asked: 'app/<b>nothing</b>');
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
    final page = Page(tester, h);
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
    final page = Page(tester, home());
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
    final h = home()..change('1.0+p1', base: '1.0', asked: ['Blue ' * 60]);
    final page = Page(tester, h);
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
    final page = Page(tester, h);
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
    final page = Page(tester, h);
    await page.show();
    expect(find.text('the disk is full'), findsOneWidget);
    await page.press(button('Try again'));
    expect(find.text('Make the buttons bigger'), findsOneWidget);
    await page.close();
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
    await setup.enter(Connection(Depot(h.depot), (_) async => throw _gone));
    setup.show(setup.apps.last);
    final shown = setup.shown;
    await Future.wait([setup.refresh(), setup.refresh()]);
    expect(setup.shown, same(shown));
    expect(h.depot.asked.where((m) => m == 'kinds'), hasLength(2));
  });
}

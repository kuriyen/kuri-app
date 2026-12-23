// The setup page on a home made up for a test, and what the person does on
// it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:kuri_pub_setup/main.dart';
import 'package:kuri_pub_setup/setup.dart';
import 'package:pub_shelf/nexus.dart';
import 'package:pub_shelf/shelf.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_tab.dart';
import 'home.dart';

/// What a service at home answers that does not run.
const gone = LinkError(fault: FaultCode.unavailable, message: 'no back end');

/// The page on `home`, at the size of a computer's window or a phone's.
class TestPage {
  TestPage(
    this.tester,
    this.home, {
    String? asked,
    FakeClient? previewer,
    this.setupService,
    this.drive,
    this.library,
    this.device,
    Fetch? nexus,
  }) : setup = Setup(
         asked: asked,
         fetch: nexus ?? (url, _) => throw StateError('asked $url'),
       ),
       previewer = previewer ?? FakeClient({'look': golden('look')});

  final WidgetTester tester;
  final Home home;
  final Setup setup;
  final FakeClient previewer;

  /// The home's setup service; null where the home runs none.
  final FakeClient? setupService;

  /// Its drive, likewise.
  final FakeClient? drive;

  /// Its library, likewise.
  final FakeClient? library;

  /// The key of the browser it is shown in.
  final String? device;

  /// The tabs the page opened, unless the browser opens none.
  final tabs = <FakeTab>[];
  bool browserOpensTabs = true;
  final followed = <Uri>[];

  /// The archive the person picks, when asked for one.
  PickedArchive? archive;

  Future<void> show({
    Size size = const Size(1280, 800),
    Map<String, Object> kept = const {},
  }) async {
    SharedPreferences.setMockInitialValues(kept);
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
        pick: () async => archive,
      ),
    );
    await tester.runAsync(
      () => setup.enter(
        Connection(
          Depot(home.depot),
          (app) async => switch (app) {
            'pub-preview' => previewer,
            'pub-setup' => setupService ?? (throw gone),
            'pub-drive' => drive ?? (throw gone),
            'pub-library' => library ?? (throw gone),
            _ => throw gone,
          },
          device: device,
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

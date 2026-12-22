// The screen, driven as a person drives it: pick a kind, a name and a
// version's box, press "Deliver to the share", and the depot is asked to
// deliver exactly that version. The harness reaches the same steps through
// window.kuriPub and so never touches these controls.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_pub_app/depot.dart';
import 'package:kuri_pub_app/front.dart';
import 'package:kuri_pub_app/main.dart';
import 'package:kuri_pub_app/patch.dart' show PatchHooks;

import 'depot_test.dart' show camera10;
import 'fake_client.dart';

void main() {
  testWidgets('a version picked on screen is the one delivered', (
    tester,
  ) async {
    final client = FakeClient({
      'kinds': golden('kinds'),
      'list': golden('list'),
      'versions': golden('versions'),
      'deliver': golden('deliver'),
    });
    final front = Front();
    await tester.runAsync(() => front.openOn(Depot(client)));
    await tester.pumpWidget(KuriPub(front: front));

    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    final deliverButton = find.widgetWithText(
      FilledButton,
      'Deliver to the share',
    );
    expect(
      tester.widget<FilledButton>(deliverButton).onPressed,
      isNull,
      reason: 'nothing picked yet',
    );

    await tap(find.text('mod.bg3  3'));
    await tap(find.text('Camera'));
    final row = find.ancestor(
      of: find.text('1.0'),
      matching: find.byType(ListTile),
    );
    await tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    expect(find.text('mod.bg3 · Camera · 1.0'), findsOneWidget);

    await tap(deliverButton);
    final asked = client.asked.where((a) => a.method == 'deliver').single;
    expect(asked.args, {
      'manifests': [
        {'alg': camera10.alg, 'hex': camera10.hex},
      ],
      'layout': 'tree',
    });
    expect(find.textContaining('2 of 2 files written'), findsOneWidget);
  });

  testWidgets('asking for a change leads to the setup page', (tester) async {
    final opened = <Uri>[];
    Future<void> show(Object? said) async {
      final front = Front();
      await tester.runAsync(
        () => front.openOn(
          Depot(FakeClient({'kinds': golden('kinds')})),
          app: ThisApp.parse(said),
        ),
      );
      await tester.pumpWidget(
        KuriPub(
          key: UniqueKey(),
          front: front,
          hooks: PatchHooks(
            openLink: opened.add,
            pickArchive: () async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    const page = {'kind': 'app', 'name': 'kuri-pub', 'channel': 'stable'};
    final button = find.byTooltip('Ask for a change');
    await show({...page, 'setup': 'https://setup.example/'});
    await tester.tap(button);
    // The setup page is told which app, and nothing else of this page.
    expect(opened.single.origin, 'https://setup.example');
    expect(opened.single.queryParameters, {'app': 'app/kuri-pub'});

    // A server that names no setup page, or none a person could trust.
    for (final setup in [null, 7, '', 'http://setup.example/', 'https:']) {
      await show({...page, 'setup': ?setup});
      expect(button, findsNothing, reason: '$setup');
    }
    await show(null);
    expect(button, findsNothing);
  });

  testWidgets('the depot\'s view fits a phone', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final front = Front();
    await tester.runAsync(
      () => front.openOn(Depot(FakeClient({'kinds': golden('kinds')}))),
    );
    await tester.pumpWidget(KuriPub(front: front));
    await tester.pumpAndSettle();
    expect(find.text('Deliver to the share'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

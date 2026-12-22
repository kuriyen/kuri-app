// The screen, driven as a person drives it: pick a kind, a name and a
// version's box, press "Deliver to the share", and the depot is asked to
// deliver exactly that version. The harness reaches the same steps through
// window.kuriPub and so never touches these controls.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError, PeerAddr;
import 'package:kuri_pub_app/front.dart';
import 'package:kuri_pub_app/main.dart';
import 'package:kuri_pub_app/patch.dart' show PatchHooks;
import 'package:shared_preferences/shared_preferences.dart';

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
        {
          'alg': 'sha256',
          'hex':
              '4ca7cc66054848429faff4dfb493f3c96ce4541eca60b81634676e401d4d3db4',
        },
      ],
      'layout': 'tree',
    });
    expect(find.textContaining('2 of 2 files written'), findsOneWidget);
  });

  testWidgets('the page shows why a link did not pair, whole', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // A key kept from before: making one needs Kuri Link's library.
    SharedPreferences.setMockInitialValues({
      'kuri-pub.key': base64.encode(List.filled(32, 7)),
    });
    final f = Front()
      ..pairWith = (key, ticket) =>
          throw const LinkError(fault: FaultCode.denied, message: 'no');
    await tester.pumpWidget(KuriPub(front: f));
    await tester.runAsync(() => f.open('KURI-LINK:ANY'));
    await tester.pump();
    expect(find.text(f.notice!), findsOneWidget);
    expect(find.text('Pair this browser'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a link for another home asks, and is left alone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'kuri-pub.key': base64.encode(List.filled(32, 7)),
      'kuri-pub.home': jsonEncode({
        'id': 'aaaaaaaaaa1',
        'addrs': [],
        'relays': [],
      }),
    });
    final asked = <String>[];
    final f = Front()
      ..readTicket = ((_) =>
          const PeerAddr(id: 'bbbbbbbbbb2', addrs: [], relays: []))
      ..freshKey = (() => Uint8List(32))
      ..pairWith = ((key, ticket) {
        asked.add(ticket);
        throw const LinkError(fault: FaultCode.denied, message: 'no');
      })
      ..connectWith = ((key, home) async => Connection(
        Depot(FakeClient({'kinds': golden('kinds')})),
        (app) => throw const LinkError(fault: FaultCode.denied, message: ''),
      ));
    await tester.pumpWidget(KuriPub(front: f));
    const page = ThisApp('app', 'kuri-pub', 'stable');
    await tester.runAsync(() => f.open('KURI-LINK:ANY', app: page));
    await tester.pump();
    expect(find.text('This link is for another home'), findsOneWidget);
    expect(find.textContaining('the home aaaaaaaaaa.'), findsOneWidget);
    expect(asked, isEmpty);

    // Changing says why it did not, and going back is one press away.
    await tester.runAsync(() async {
      await tester.tap(find.text('Change to bbbbbbbbbb'));
      await pumpEventQueue();
    });
    await tester.pump();
    expect(asked, ['KURI-LINK:ANY']);
    expect(find.textContaining('still has the home it had'), findsOneWidget);

    await tester.runAsync(() => f.open('KURI-LINK:ANY', app: page));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Stay with aaaaaaaaaa'));
      await pumpEventQueue();
    });
    await tester.pumpAndSettle();
    expect(f.phase, Phase.ready);
    expect(f.app, page, reason: 'the page is still what it was');
    expect(asked, hasLength(1));
  });

  testWidgets('asking for a change leads to the setup page', (tester) async {
    final opened = <Uri>[];
    Future<void> show(Object? said) async {
      final front = Front();
      await tester.runAsync(
        () => front.openOn(
          Depot(FakeClient({'kinds': golden('kinds')})),
          app: ThisApp.parse(said, here: Uri.parse('https://pub.example/')),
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

    // A server that names no setup page, or none a person could trust: one on
    // this page's own host shares what a change to this page can reach.
    for (final setup in [
      null,
      7,
      '',
      'http://setup.example/',
      'https:',
      'https://pub.example/setup/',
      'https://PUB.example:8443/',
    ]) {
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

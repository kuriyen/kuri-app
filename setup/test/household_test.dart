// Who lives in the home and what it runs, on the setup page: beside the apps,
// and there before the home has any.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:kuri_pub_setup/main.dart';
import 'package:kuri_pub_setup/setup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home.dart';
import 'page.dart';

Uint8List said(Object? value) =>
    Uint8List.fromList(cbor.encode(CborValue(value)));

final _key = 'aa' * 32;

/// Ana, on this browser, who has a service that runs.
FakeClient living() => FakeClient({
  'household': said({
    'number': 3,
    'done': 3,
    'persons': [
      {
        'person': 'ana',
        'display': 'Ana',
        'minor': false,
        'owner': true,
        'agents': <Object>[],
        'services': <Object>[],
        'devices': [
          {'device': _key, 'role': 'setup', 'paired': true},
        ],
        'tickets': <Object>[],
      },
    ],
    'services': [
      {'service': 'drive', 'added': true, 'runs': true, 'given': true},
    ],
    'pages': {
      'setup': ['https://setup.example'],
      'page': ['https://pub.example'],
      'preview': <Object>[],
    },
    'waiting': <Object>[],
  }),
});

void main() {
  testWidgets('the household is read once looked at, and shown', (
    tester,
  ) async {
    final setup = living();
    final page = TestPage(tester, home(), setupService: setup, device: _key);
    await page.show();
    expect(setup.asked, isEmpty);
    await page.press(find.text('People'));
    expect(setup.asked.single.method, 'household');
    await page.press(find.text('Ana'));
    expect(find.text('This browser'), findsOneWidget);
    await page.press(find.text('Services'));
    expect(find.text('Runs'), findsOneWidget);
    await page.close();
  });

  testWidgets('a home without a setup service says so there alone', (
    tester,
  ) async {
    final page = TestPage(tester, home());
    await page.show();
    await page.press(find.text('People'));
    expect(find.textContaining('does not have it yet'), findsOneWidget);
    await page.press(find.text('Apps'));
    expect(find.textContaining('does not have it yet'), findsNothing);
    await page.close();
  });

  testWidgets('a folder is shared with those who live there', (tester) async {
    final drive = FakeClient({
      'all_places': said([
        {
          'place': 'p1',
          'name': 'Family',
          'kind': 'files',
          'root': '/srv',
          'dir': 'family',
          'read': {
            'group': 'owners',
            'persons': ['ana'],
          },
          'write': {'group': 'owners'},
          'tag': '1',
        },
      ]),
    });
    final page = TestPage(tester, home(), setupService: living(), drive: drive);
    await page.show();
    await page.press(find.text('Folders'));
    expect(find.text('May look: Owners, Ana'), findsOneWidget);
    await page.close();
  });

  testWidgets('an owner is one by what setup says, whatever the depot does', (
    tester,
  ) async {
    final h = home()..depot.denied = {'kinds'};
    final page = TestPage(tester, h, setupService: living());
    await page.show();
    expect(find.textContaining('for the owners of the home'), findsNothing);
    await page.press(find.text('People'));
    expect(find.text('Ana'), findsOneWidget);
    await page.close();
  });

  testWidgets('a page paired just now waits to be let in', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final h = home()..depot.denied = {'kinds'};
    final setup = Setup(letIn: const Duration(milliseconds: 100))
      ..freshKey = (() => Uint8List(32))
      ..pairWith = ((key, ticket) async => const PeerAddr(
        id: 'aaaaaaaaaa1',
        addrs: [],
        relays: ['https://relay.example/'],
      ))
      ..connectWith = ((key, to) async =>
          Connection(Depot(h.depot), (_) async => throw gone));
    await tester.pumpWidget(SetupPage(setup: setup));
    await tester.runAsync(() async {
      final opened = setup.open('KURI-LINK:ANY');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.text('One moment'), findsOneWidget);
      h.depot.denied = {};
      await opened;
    });
    await tester.pump();
    expect(find.text('One moment'), findsNothing);
    expect(find.text('People'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('every part is reached on a small phone', (tester) async {
    final page = TestPage(tester, home(), setupService: living());
    await page.show(size: const Size(320, 568));
    await page.press(find.text('Services'));
    expect(find.text('Files'), findsOneWidget);
    await page.press(find.text('Folders'));
    expect(tester.takeException(), isNull);
    await page.close();
  });
}

// Which folders the home shares, on the setup page: beside the apps and the
// mods, read once looked at, and kept while the others are.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/owners.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError;

import 'home.dart';
import 'page.dart';

Uint8List said(Object? value) =>
    Uint8List.fromList(cbor.encode(CborValue(value)));

FakeClient sharing() => FakeClient({
  'all_places': said([
    {
      'place': 'p1',
      'name': 'Family',
      'kind': 'files',
      'root': '/srv',
      'dir': 'family',
      'read': {'group': 'everyone'},
      'write': {'group': 'adults'},
      'tag': '1',
    },
  ]),
  'remove_place': said(null),
});

void main() {
  final folders = find.text('Folders');

  testWidgets('the folders are read once looked at, and stay as they were', (
    tester,
  ) async {
    final drive = sharing();
    final page = TestPage(tester, home(), drive: drive);
    await page.show();
    expect(drive.asked, isEmpty);

    await page.press(folders);
    expect(drive.asked.single.method, 'all_places');
    expect(find.text('/srv/family'), findsOneWidget);
    expect(find.text('May change: Adults'), findsOneWidget);
    // The page's own button reads the apps, and is not here.
    expect(find.byTooltip('Look again').hitTestable(), findsOneWidget);

    await page.press(find.text('Family'));
    await tester.enterText(find.byType(TextField).hitTestable().first, 'Us');
    await page.press(find.text('Apps'));
    await page.press(folders);
    expect(find.widgetWithText(TextField, 'Us'), findsOneWidget);
    expect(drive.asked, hasLength(1));
    await page.close();
  });

  testWidgets('sharing one stops at home', (tester) async {
    final drive = sharing();
    final page = TestPage(tester, home(), drive: drive);
    await page.show();
    await page.press(folders);
    await page.press(find.text('Family'));
    await page.press(find.text('Stop sharing'));
    await page.press(find.widgetWithText(FilledButton, 'Stop sharing'));
    final asked = drive.asked.last;
    expect(asked.method, 'remove_place');
    expect(asked.args, {'place': 'p1', 'tag': '1'});
    expect(find.text('No folder is shared yet'), findsOneWidget);
    await page.close();
  });

  testWidgets('a browser paired before there was a drive is told', (
    tester,
  ) async {
    const refused = LinkError(fault: FaultCode.denied, message: 'not granted');
    final page = TestPage(
      tester,
      home(),
      drive: FakeClient({'all_places': refused}),
    );
    await page.show();
    await page.press(folders);
    expect(find.textContaining('Pair the browser again'), findsOneWidget);
    await page.press(find.text('Apps'));
    expect(find.textContaining('Pair the browser again'), findsNothing);
    await page.close();
  });

  testWidgets('a home without a drive says it is not there', (tester) async {
    final page = TestPage(tester, home());
    await page.show(size: const Size(390, 800));
    await page.press(folders);
    expect(find.textContaining('can\'t be reached'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await page.close();
  });

  testWidgets('someone who is no owner sees no folders', (tester) async {
    final h = home()..depot.denied = {'kinds'};
    final drive = sharing();
    final page = TestPage(tester, h, drive: drive);
    await page.show();
    expect(folders, findsNothing);
    expect(find.byType(RulesView), findsNothing);
    expect(drive.asked, isEmpty);
    await page.close();
  });
}

// What the home reads from and who reads it, on the setup page: led to from
// the services, and made of a folder that the drive shows.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_library/owners.dart';

import 'home.dart';
import 'page.dart';

Uint8List said(Object? value) =>
    Uint8List.fromList(cbor.encode(CborValue(value)));

FakeClient running({bool library = true, bool drive = true}) => FakeClient({
  'household': said({
    'number': 3,
    'done': 3,
    'persons': <Object>[],
    'services': [
      {'service': 'drive', 'added': drive, 'runs': drive, 'given': true},
      {'service': 'library', 'added': library, 'runs': library, 'given': true},
    ],
    'pages': {
      'setup': ['https://setup.example'],
      'page': <Object>[],
      'preview': <Object>[],
    },
    'waiting': <Object>[],
  }),
  'add_library': said({
    'id': 1,
    'name': 'novels',
    'folders': ['/srv/novels'],
  }),
});

FakeClient books() => FakeClient({
  'rules': said({
    'libraries': <Object>[],
    'minor_age_rating': 2,
    'minor_unrated': false,
    'ratings': [
      {'rating': 2, 'title': 'Early Childhood'},
    ],
  }),
});

FakeClient folders() => FakeClient({
  'all_places': said(<Object>[]),
  'roots': said([
    {'root': '/srv/novels'},
  ]),
  'browse': said({'free': true, 'items': <Object>[]}),
});

void main() {
  final tab = find.widgetWithText(Tab, 'Library');

  testWidgets('a library is made of a folder that the drive shows', (
    tester,
  ) async {
    final setup = running();
    final library = books();
    final page = TestPage(
      tester,
      home(),
      setupService: setup,
      drive: folders(),
      library: library,
    );
    await page.show();
    await page.press(find.text('Services'));
    expect(library.asked, isEmpty);
    await page.press(find.text('Say what is in it, and who reads it'));
    expect(library.asked.single.method, 'rules');
    await page.press(find.text('Make a library'));
    await page.press(find.text('Choose'));
    await page.press(find.text('Choose this folder'));
    await page.press(find.text('Make it'));
    final made = setup.asked.singleWhere((a) => a.method == 'add_library');
    expect(made.args, {'name': 'novels', 'folder': '/srv/novels'});
    await page.close();
  });

  testWidgets('where the drive does not run, the path is typed', (
    tester,
  ) async {
    final page = TestPage(
      tester,
      home(),
      setupService: running(drive: false),
      library: books(),
    );
    await page.show();
    await page.press(tab);
    await page.press(find.text('Make a library'));
    expect(find.text('Choose'), findsNothing);
    await page.close();
  });

  testWidgets('a home without a library leads to its services', (tester) async {
    final page = TestPage(
      tester,
      home(),
      setupService: running(library: false),
    );
    await page.show(size: const Size(320, 568));
    await page.press(tab);
    expect(find.text('The home has no library yet'), findsOneWidget);
    expect(find.byType(LibrariesView), findsNothing);
    await page.press(find.text('To the services'));
    expect(find.textContaining('What the home runs'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await page.close();
  });

  testWidgets('and the services lead to the folders', (tester) async {
    final drive = folders();
    final page = TestPage(
      tester,
      home(),
      setupService: running(),
      drive: drive,
    );
    await page.show();
    await page.press(find.text('Services'));
    await page.press(find.text('Say which folders, and for whom'));
    expect(find.text('No folder is shared yet'), findsOneWidget);
    await page.close();
  });
}

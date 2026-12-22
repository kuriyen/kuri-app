// The mods on the setup page: beside the apps and not among them, opened for
// one, published, moved between versions and back, and the key to Nexus.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_shelf/nexus.dart';
import 'package:pub_shelf/shelf.dart';
import 'package:pub_shelf/shelf_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home.dart';
import 'page.dart';

const _keptAs = 'kuri-pub.nexus-key';

/// The home of the other tests, with a mod in two versions, the first in
/// use, one no channel names, and a list of the first.
Home modded() {
  final h = home();
  void mod(String name, String version, {String? channel}) => h.depot.add(
    {
      'kind': 'mod.bg3',
      'name': name,
      'version': version,
      'meta': {'nexus.game': 'baldursgate3', 'nexus.mod': '100'},
    },
    files: {'$name.pak': utf8.encode('$name $version')},
    channel: channel,
  );
  mod('Camera', '1.0', channel: 'stable');
  mod('Camera', '1.1');
  mod('Tooltips', '3');
  h.depot.add({
    'kind': 'mod.bg3',
    'name': 'Evening',
    'version': '1',
    'deps': [
      {'kind': 'mod.bg3', 'name': 'Camera', 'req': '1.0'},
    ],
  }, channel: 'stable');
  return h;
}

String? stable(Home h, String name) =>
    h.depot.channels['mod.bg3']![name]?['stable']?.$1;

/// Nexus, for one key and one mod, keeping what it was asked.
class Nexus {
  final asked = <(Uri, Map<String, String>)>[];

  Future<Fetched> call(Uri url, Map<String, String> headers) async {
    asked.add((url, headers));
    if (headers['apikey'] != 'good-key') return const Fetched(401, '{}');
    return switch (url.path) {
      '/v1/users/validate.json' => const Fetched(200, '{"name": "ana"}'),
      '/v1/games/baldursgate3/mods/100.json' => Fetched(
        200,
        jsonEncode({
          'name': 'Camera',
          'summary': 'See [url=https://bad.example]<b>here</b>[/url]',
          'version': '1.1',
          'author': 'A',
          'picture_url': 'https://bad.example/a.png',
        }),
      ),
      _ => const Fetched(404, '{}'),
    };
  }
}

PickedArchive zip(Map<String, String> files) {
  final a = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    a.addFile(ArchiveFile.bytes(key, utf8.encode(value)));
  }
  return PickedArchive.bytes(
    'download.zip',
    Uint8List.fromList(ZipEncoder().encodeBytes(a)),
  );
}

/// A window tall enough that a shelf and an item opened are laid out whole.
const tall = Size(1280, 1600);

void main() {
  final mods = find.text('Mods').first;
  Finder inDialog(Finder what) =>
      find.descendant(of: find.byType(ItemDialog), matching: what);

  /// Presses what is further down in the item opened.
  Future<void> pressBelow(TestPage page, Finder what) async {
    await page.tester.scrollUntilVisible(
      inDialog(what),
      200,
      scrollable: inDialog(find.byType(Scrollable)).first,
    );
    await page.press(inDialog(what));
  }

  testWidgets('the mods are beside the apps, and read once looked at', (
    tester,
  ) async {
    final page = TestPage(tester, modded());
    await page.show(size: tall);
    expect(find.byType(ShelfView), findsNothing);
    expect(page.home.depot.asked, isNot(contains('publish')));
    await tester.enterText(find.byType(TextField), 'Make it ');

    await page.press(mods);
    expect(find.text('Camera').hitTestable(), findsWidgets);
    expect(find.text('Evening').hitTestable(), findsWidgets);
    expect(find.text('kuri-pub').hitTestable(), findsNothing);
    expect(page.setup.shelf.games.keys, ['bg3'], reason: 'the apps are apart');

    await page.press(find.text('Apps'));
    expect(find.text('Make it ').hitTestable(), findsOneWidget);
    await page.close();
  });

  testWidgets('a mod the person came from is opened', (tester) async {
    final page = TestPage(tester, modded(), asked: 'mod.bg3/Camera');
    await page.show();
    expect(inDialog(find.text('Camera')), findsWidgets);
    expect(page.home.depot.published, isEmpty);
    expect(page.home.depot.delivered, isEmpty);
    await page.close();
  });

  testWidgets('a name from the link that is on no shelf is passed over', (
    tester,
  ) async {
    final page = TestPage(tester, modded(), asked: 'mod.bg3/<b>nothing<b>');
    await page.show();
    expect(find.byType(ShelfView), findsOneWidget);
    expect(find.byType(ItemDialog), findsNothing);
    expect(find.textContaining('nothing<b>'), findsNothing);
    await page.close();
  });

  testWidgets('another version is chosen, and taken back', (tester) async {
    final page = TestPage(tester, modded(), asked: 'mod.bg3/Camera');
    await page.show();
    await page.press(inDialog(find.text('Versions')));
    await page.press(inDialog(find.text('Use 1.1')));
    expect(stable(page.home, 'Camera'), '1.1');
    expect(page.setup.shelf.find('mod.bg3', 'Camera')!.version, '1.1');
    expect(inDialog(find.text('1.1 is in use now.')), findsOneWidget);

    await page.press(inDialog(find.text('Go back to 1.0')).first);
    expect(stable(page.home, 'Camera'), '1.0');
    expect(page.setup.shelf.find('mod.bg3', 'Camera')!.version, '1.0');
    await page.close();
  });

  testWidgets('a choice made after someone else\'s changes nothing', (
    tester,
  ) async {
    final page = TestPage(tester, modded(), asked: 'mod.bg3/Camera');
    await page.show();
    await page.press(inDialog(find.text('Versions')));
    page.home.depot.add({
      'kind': 'mod.bg3',
      'name': 'Camera',
      'version': '1.2',
    }, channel: 'stable');
    await page.press(inDialog(find.text('Use 1.1')));
    expect(stable(page.home, 'Camera'), '1.2');
    expect(
      inDialog(find.textContaining('Someone chose another version')),
      findsOneWidget,
    );
    expect(page.setup.shelf.find('mod.bg3', 'Camera')!.version, '1.2');
    await page.close();
  });

  testWidgets('one never chosen says so, and is followed once it is', (
    tester,
  ) async {
    final page = TestPage(tester, modded(), asked: 'mod.bg3/Tooltips');
    await page.show();
    await page.press(inDialog(find.text('Versions')));
    expect(inDialog(find.textContaining('None was chosen yet')), findsOne);
    await page.press(inDialog(find.text('Use 3')));
    expect(stable(page.home, 'Tooltips'), '3');
    expect(
      page.setup.shelf.find('mod.bg3', 'Tooltips')!.channels['stable'],
      '3',
    );
    await page.close();
  });

  testWidgets('a download is published, chosen, and its list follows', (
    tester,
  ) async {
    final page = TestPage(tester, modded(), asked: 'mod.bg3/Camera')
      ..archive = zip({'Camera/Camera.pak': 'Camera 2'});
    await page.show(size: tall);
    await page.press(inDialog(find.text('Versions')));
    await pressBelow(page, find.textContaining('Publish another .zip'));
    await tester.enterText(find.byType(TextField).last, '2');
    await page.settle();
    await page.press(find.widgetWithText(FilledButton, 'Publish'));
    expect(page.home.depot.published, ['mod.bg3/Camera@2']);
    await tester.scrollUntilVisible(
      find.text('Camera 2 is published. 1.0 stays in use.'),
      200,
      scrollable: inDialog(find.byType(Scrollable)).first,
    );
    await pressBelow(page, find.text('Publish Evening 2 with it'));
    expect(stable(page.home, 'Evening'), '2');
    await tester.drag(inDialog(find.byType(ListView)), const Offset(0, 900));
    await pressBelow(page, find.text('Use 2'));
    expect(stable(page.home, 'Camera'), '2');
    await page.close();
  });

  testWidgets('the key is kept once Nexus takes it, and goes at one press', (
    tester,
  ) async {
    final nexus = Nexus();
    final page = TestPage(tester, modded(), nexus: nexus.call);
    await page.show(size: tall);
    await page.press(mods);
    expect(nexus.asked, isEmpty, reason: 'no key, no request');
    final prefs = await SharedPreferences.getInstance();

    await page.press(find.text('Nexus key'));
    await tester.enterText(find.byType(TextField).last, 'bad-key');
    await page.press(find.text('Keep'));
    expect(find.text('Nexus refused the API key'), findsOneWidget);
    expect(prefs.getString(_keptAs), isNull);

    await tester.enterText(find.byType(TextField).last, 'good-key');
    await page.press(find.text('Keep'));
    expect(prefs.getString(_keptAs), 'good-key');
    expect(
      {for (final (url, _) in nexus.asked) url.origin},
      {'https://api.nexusmods.com'},
    );

    // What Nexus says of a mod is text and nothing else.
    final camera = page.setup.shelf.find('mod.bg3', 'Camera')!;
    expect(camera.mod!.picture, isNull, reason: 'from another host');
    await page.press(find.text('Camera').first);
    expect(inDialog(find.text(camera.mod!.summary)), findsOneWidget);
    await page.press(find.text('Close'));

    await page.press(find.byTooltip('Forget the Nexus key'));
    expect(prefs.getString(_keptAs), isNull);
    expect(page.setup.shelf.nexus, isNull);
    await page.close();
  });

  testWidgets('they fit a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final page = TestPage(
      tester,
      modded(),
      nexus: Nexus().call,
      asked: 'mod.bg3/Camera',
    );
    await page.show(
      size: const Size(320, 640),
      kept: const {_keptAs: 'good-key'},
    );
    await pressBelow(page, find.text('Versions'));
    await pressBelow(page, find.text('Use 1.1'));
    expect(stable(page.home, 'Camera'), '1.1');
    await tester.drag(inDialog(find.byType(ListView)), const Offset(0, 5000));
    await page.settle();
    await page.press(find.byTooltip('Close'));
    // The whole shelf.
    tester.view.physicalSize = const Size(320, 4000);
    await page.settle();
    expect(find.text('Tooltips'), findsWidgets);
    expect(tester.takeException(), isNull);
    await page.close();
  });

  testWidgets('someone who is no owner sees no mods either', (tester) async {
    final h = modded();
    h.depot.denied = {'kinds'};
    final page = TestPage(tester, h, asked: 'mod.bg3/Camera');
    await page.show();
    expect(find.textContaining('for the owners of the home'), findsOneWidget);
    expect(find.text('Mods'), findsNothing);
    expect(find.byType(ShelfView), findsNothing);
    await page.close();
  });
}

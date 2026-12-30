import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_look/kai.dart';
import 'package:kuri_notes/kuri_notes.dart';
import 'package:kuri_notes/src/notes.dart';
import 'package:kuri_notes/src/notes_page.dart';
import 'package:kuri_notes/src/parts.dart';
import 'package:kuri_notes/src/strings.dart';
import 'package:kuri_notes/src/todo_view.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import '../example/main.dart';
import 'fake_notes.dart';

const wide = Size(1280, 900);
const phone = Size(390, 780);
const en = NoteStrings.en;
const offline = BackendError('unreachable', offline: true);

void main() {
  late FakeNotes all;
  late FakeHost host;
  late FakeNoteBackend ana;
  late Notes notes;

  setUp(() {
    all = FakeNotes();
    host = FakeHost();
    ana = all.at('ana');
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = wide,
    String place = '',
    Locale locale = const Locale('en'),
    double text = 1,
    String as = 'ana',
    Who? who,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    host.place.value = place;
    notes = Notes(
      Shell(who: who ?? FakeHousehold(as), backend: all.at(as), host: host),
      now: () => DateTime(2026, 12, 24, 18),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: wabLight,
        home: Scaffold(body: NotesPage(notes: notes)),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A test of the page, which is stopped at its end.
  void testPage(String what, WidgetTesterCallback test) =>
      testWidgets(what, (tester) async {
        await test(tester);
        await tester.pumpWidget(const SizedBox());
        notes.stop();
        await tester.pump(const Duration(minutes: 1));
      });

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.pump();
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  /// The person stops writing for a while.
  Future<void> pauses(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  Finder field(String text) => find.widgetWithText(TextField, text);
  Finder options(String of) => find.byTooltip(en.optionsOf(of));

  /// What the fields show, one after another.
  List<String> fields(WidgetTester tester) => [
    for (final field in tester.widgetList<TextField>(find.byType(TextField)))
      field.controller!.text,
  ];

  String? focused(WidgetTester tester) {
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      if (field.focusNode?.hasFocus ?? false) return field.controller!.text;
    }
    return null;
  }

  testPage('the list, and beside it the note that is opened', (tester) async {
    all
      ..text('ana', '', 'Spare key\nwith Cy')
      ..list(
        'bo',
        'Groceries',
        ['Milk', 'Eggs'],
        done: ['Milk'],
        shared: ['ana'],
      );
    await open(tester);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Eggs'), findsOneWidget, reason: 'what is to do');
    expect(find.text('1 of 2 done  ·  Bo  ·  10:02'), findsOneWidget);
    expect(find.text(en.choose), findsOneWidget);
    // One without a title is known by how it begins.
    await press(tester, find.text('Spare key'));
    expect(host.place.value, 'n/n1');
    expect(field('Spare key\nwith Cy'), findsOneWidget);
    expect(find.textContaining(en.onlyMine), findsOneWidget);
    await press(tester, find.text('Groceries').first);
    expect(host.place.value, 'n/n2');
    expect(find.textContaining('Bo’s'), findsOneWidget);
    host.back();
    await tester.pumpAndSettle();
    expect(host.place.value, '', reason: 'back leads to the list at once');
  });

  testPage('on a phone one is over the other', (tester) async {
    all.text('ana', 'Keys', 'With Cy');
    await open(tester, size: phone);
    await press(tester, find.text('Keys'));
    expect(find.byTooltip(en.newNote), findsNothing);
    await press(tester, find.byTooltip(en.notes));
    expect(host.place.value, '');
    expect(find.byTooltip(en.newNote), findsOneWidget);
    // Come to by its address, the list is behind it all the same.
    host.place.value = 'n/n1';
    await tester.pumpAndSettle();
    await press(tester, find.byTooltip(en.notes));
    expect(host.place.value, '');
  });

  testPage('a new note, called something and written', (tester) async {
    await open(tester);
    expect(find.text(en.nothing), findsOneWidget);
    // With the keys, the button that is pressed has the keyboard.
    Focus.of(
      tester.element(find.byIcon(Icons.note_add_outlined)),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final note = all.notes.values.single;
    expect(host.place.value, 'n/${note.id}');
    expect(focused(tester), '', reason: 'the title waits to be written');
    await tester.enterText(find.byType(TextField).first, 'Soup');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(note.title, 'Soup');
    await tester.enterText(find.byType(TextField).last, 'Leeks');
    await tester.pump();
    expect(find.text(en.saving), findsOneWidget);
    await pauses(tester);
    expect(note.text, 'Leeks');
    expect(find.text(en.saving), findsNothing);
    expect(find.text('Soup'), findsNWidgets(2), reason: 'in the list too');
  });

  testPage('a new list, a line at a time', (tester) async {
    await open(tester);
    await press(tester, find.byTooltip(en.newList));
    final list = all.notes.values.single;
    final adding = find.byType(TextField).last;
    await tester.tap(adding);
    await tester.enterText(adding, 'Milk\n');
    await tester.pumpAndSettle();
    expect([for (final item in list.items) item.text], ['Milk']);
    expect(focused(tester), '', reason: 'the next can be written at once');
    // Lines from elsewhere are as many items.
    await tester.enterText(adding, 'Eggs\r\n\n Rice\t \nBre');
    await tester.pumpAndSettle();
    expect(
      [for (final item in list.items) item.text],
      ['Milk', 'Eggs', 'Rice'],
    );
    expect(fields(tester).last, 'Bre');
    await press(tester, find.widgetWithIcon(IconButton, Icons.check));
    expect(list.items.last.text, 'Bread'.substring(0, 3));
    expect(fields(tester).last, '');
  });

  testPage('what is done goes below, with who did it', (tester) async {
    final list = all.list('ana', 'Groceries', ['Milk', 'Eggs'], shared: ['bo']);
    list.item('Eggs').done = (by: 'bo', at: DateTime(2026, 12, 24, 9, 5));
    await open(tester, place: 'n/n1');
    expect(find.text('Bo, 09:05'), findsOneWidget);
    await press(tester, find.byType(Checkbox).first);
    expect(list.item('Milk').done!.by, 'ana');
    expect(find.text('${en.done}  2'), findsOneWidget);
    expect(find.textContaining('${en.you}, '), findsOneWidget);
    await press(tester, find.text('${en.done}  2'));
    expect(field('Eggs'), findsNothing);
    await press(tester, find.text('${en.done}  2'));
    await press(tester, find.byType(Checkbox).first);
    expect(list.item('Milk').done, isNull);
    await press(tester, find.byTooltip(en.removeDone));
    await press(tester, find.text(en.remove));
    expect([for (final item in list.items) item.text], ['Milk']);
  });

  testPage('an item is cut in two, and an empty one goes', (tester) async {
    final list = all.list('ana', 'Groceries', ['Milk, eggs', 'Rice']);
    await open(tester, place: 'n/n1');
    await tester.tap(field('Milk, eggs'));
    await tester.enterText(field('Milk, eggs'), 'Milk\neggs');
    await tester.pumpAndSettle();
    List<String> texts() => [for (final item in list.items) item.text];
    expect(texts(), ['Milk', 'eggs', 'Rice']);
    expect(focused(tester), 'eggs');
    await tester.enterText(field('eggs'), '');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(texts(), ['Milk', 'Rice']);
    expect(focused(tester), 'Milk');
  });

  testPage('items are moved by the menu, the keys and the hand', (
    tester,
  ) async {
    final list = all.list(
      'ana',
      'Groceries',
      ['Milk', 'Eggs', 'Rice', 'Salt'],
      done: ['Eggs'],
    );
    await open(tester, place: 'n/n1');
    List<String> texts() => [for (final item in list.items) item.text];
    await press(tester, options('Rice'));
    expect(find.text(en.moveDown), findsOneWidget);
    await press(tester, find.text(en.moveUp));
    expect(texts(), ['Rice', 'Milk', 'Eggs', 'Salt']);
    await tester.tap(field('Milk'));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(texts(), ['Rice', 'Eggs', 'Salt', 'Milk']);
    final drag = await tester.startGesture(
      tester.getCenter(find.byIcon(Icons.drag_indicator).last),
      kind: PointerDeviceKind.mouse,
    );
    for (var n = 0; n < 8; n++) {
      await drag.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(texts().first, 'Milk');
  });

  testPage('one that is removed can be put back', (tester) async {
    final list = all.list('ana', 'Groceries', ['Milk', 'Eggs']);
    await open(tester, place: 'n/n1');
    await press(tester, options('Milk'));
    await press(tester, find.text(en.remove));
    expect(list.items, hasLength(1));
    await press(tester, find.text(en.undo));
    expect([for (final item in list.items) item.text], ['Milk', 'Eggs']);
  });

  testPage('two wrote at once: both are shown, and one is chosen', (
    tester,
  ) async {
    final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
    await open(tester, place: 'n/n1');
    void boWrites(String text) {
      note
        ..text = text
        ..version = 'by bo: $text';
      all.moved(note, by: 'bo');
    }

    await tester.enterText(field('Leeks'), 'Leeks, mine');
    boWrites('Leeks, his');
    await pauses(tester);
    expect(find.text(en.parted), findsOneWidget);
    expect(field('Leeks, mine'), findsOneWidget);
    expect(find.text('Leeks, his'), findsWidgets);
    expect(find.text(en.notSaved), findsOneWidget);
    await press(tester, find.text(en.keepMine));
    expect(note.text, 'Leeks, mine');
    expect(find.text(en.parted), findsNothing);
    await tester.enterText(field('Leeks, mine'), 'Leeks, mine again');
    boWrites('');
    await pauses(tester);
    expect(find.text(en.nowEmpty), findsOneWidget);
    await press(tester, find.text(en.takeTheirs));
    expect(note.text, '');
    expect(notes.unsaved, isFalse);
  });

  testPage('an item that went meanwhile is offered again', (tester) async {
    final list = all.list('ana', 'Groceries', ['Milk', 'Eggs']);
    await open(tester, place: 'n/n1');
    await tester.enterText(field('Eggs'), 'Twelve eggs');
    list.items.removeLast();
    all.moved(list, by: 'bo');
    await pauses(tester);
    expect(find.text(en.orphan), findsOneWidget);
    await press(tester, find.text(en.putBack));
    expect(list.items.last.text, 'Twelve eggs');
    expect(find.text(en.orphan), findsNothing);
  });

  testPage('out of reach, it says that nothing is lost', (tester) async {
    final note = all.text('ana', 'Soup', 'Leeks');
    await open(tester, place: 'n/n1');
    ana.fails['note.write'] = offline;
    await tester.enterText(field('Leeks'), 'Leeks, potatoes');
    await pauses(tester);
    expect(find.text(en.kept), findsOneWidget);
    expect(find.textContaining(en.notSaved), findsWidgets);
    ana.fails.clear();
    await press(tester, find.text(en.tryAgain));
    expect(note.text, 'Leeks, potatoes');
    expect(find.text(en.kept), findsNothing);
  });

  testPage('it is shared, and not with everyone', (tester) async {
    final note = all.text('ana', 'Soup', '');
    await open(tester, place: 'n/n1');
    await press(tester, find.byTooltip(en.share));
    expect(find.text('Ana’s agent'), findsOneWidget);
    await press(tester, find.text('Helper'));
    expect(note.shared, {helper});
    await press(tester, find.text('Cy'));
    expect(note.shared, {helper});
    // No reason is guessed at.
    expect(find.text('This note cannot be shared with Cy.'), findsOneWidget);
    await press(tester, find.text('Helper'));
    await press(tester, find.text('Cy'));
    expect(note.shared, {'cy'});
    expect(find.textContaining('cannot be shared'), findsNothing);
    await press(tester, find.text(en.close));
    expect(find.textContaining('Shared with Cy'), findsOneWidget);
  });

  testPage('whoever has it shared may leave it, and no more', (tester) async {
    final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana', 'cy']);
    await open(tester, place: 'n/n1');
    expect(find.byTooltip(en.share), findsNothing);
    await press(tester, find.byTooltip(en.whoHasIt));
    expect(find.text(en.owner), findsOneWidget);
    expect(find.text(en.you), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    await press(tester, find.text(en.close));
    await press(tester, find.byTooltip(en.options));
    expect(find.text(en.delete), findsNothing);
    await press(tester, find.text(en.leave));
    await press(tester, find.text(en.leaveYes));
    expect(note.shared, {'cy'});
    expect(host.place.value, '');
    expect(find.text(en.nothing), findsOneWidget);
  });

  testPage('of someone who left it says so', (tester) async {
    all
      ..left.add('bo')
      ..text('bo', 'Soup', 'Leeks', shared: ['ana', 'cy']);
    await open(tester, place: 'n/n1');
    expect(find.text(en.ownerLeft), findsOneWidget);
    expect(find.textContaining('Changed by Someone who left'), findsOneWidget);
    expect(find.byTooltip(en.share), findsNothing);
    await press(tester, find.byTooltip(en.options));
    expect(find.text(en.leave), findsOneWidget);
  });

  testPage('it is deleted once the person is sure', (tester) async {
    all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
    await open(tester);
    await press(tester, find.text('Soup'));
    await press(tester, find.byTooltip(en.options));
    await press(tester, find.text(en.delete));
    expect(find.text(en.deleteSharedWhy), findsOneWidget);
    await press(tester, find.text(en.cancel));
    expect(all.notes, hasLength(1));
    await press(tester, find.byTooltip(en.options));
    await press(tester, find.text(en.delete));
    await press(tester, find.text(en.delete));
    expect(all.notes, isEmpty);
    expect(host.place.value, '');
  });

  testPage('what is written has all the room there is', (tester) async {
    all
      ..text('ana', 'Soup', 'Leeks')
      ..list('ana', 'Shop', ['Milk']);
    await open(tester, place: 'n/n1');
    expect(tester.getSize(field('Leeks')).height, greaterThan(600));
    host.place.value = 'n/n2';
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(TodoView)).height, greaterThan(600));
  });

  testPage('one that goes leaves what was written in it', (tester) async {
    final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
    await open(tester, place: 'n/n1');
    await tester.enterText(field('Leeks'), 'Leeks, potatoes');
    all.notes.clear();
    all.tell(notes: [note.id]);
    await pauses(tester);
    expect(find.text(en.gone), findsOneWidget);
    expect(find.text('Leeks, potatoes'), findsOneWidget);
    await press(tester, find.text(en.makeNote));
    expect(all.notes.values.single.text, 'Leeks, potatoes');
    expect(host.place.value, 'n/${all.notes.keys.single}');
    expect(host.store, isEmpty);
  });

  testPage('an address of none', (tester) async {
    await open(tester, place: 'n/n%F09', size: phone);
    expect(find.text(en.gone), findsOneWidget);
    await press(tester, find.byTooltip(en.notes));
    expect(host.place.value, '');
  });

  testPage('a page that may not use notes says so', (tester) async {
    ana.fails['note.list'] = const BackendError('denied');
    ana.fails['note.people'] = const BackendError('denied');
    await open(tester);
    expect(find.text(en.why(const BackendError('denied'))), findsOneWidget);
    ana.fails.clear();
    await press(tester, find.text(en.tryAgain));
    expect(find.text(en.nothing), findsOneWidget);
  });

  testPage('a home that has no notes says that they are out of reach', (
    tester,
  ) async {
    ana
      ..ready = false
      ..fails['note.list'] = offline
      ..fails['note.people'] = offline;
    tester.view
      ..physicalSize = wide
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    notes = Notes(Shell(who: FakeHousehold('ana'), backend: ana, host: host));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotesPage(notes: notes)),
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text(en.why(offline)), findsOneWidget);
  });

  testPage('what they kept is on an open note once they are known', (
    tester,
  ) async {
    all.list('ana', 'Shop', ['Milk']);
    final who = Later();
    await open(tester, place: 'n/n1', who: who);
    host.store['draft/n1'] = '{"words":{},"doing":[],"adding":"Bread"}';
    who.come();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Bread'), findsOneWidget);
  });

  testPage('links are opened outside', (tester) async {
    all
      ..text('ana', 'Soup', 'From https://example.org/soup, by hand')
      ..list('ana', 'Shop', ['Pan https://shop.example/pan']);
    await open(tester, place: 'n/n1');
    await press(tester, find.text('example.org/soup'));
    host.go('n/n2');
    await tester.pumpAndSettle();
    await press(tester, options('Pan https://shop.example/pan'));
    await press(tester, find.text('Open shop.example/pan'));
    expect(
      [for (final link in host.links) '$link'],
      ['https://example.org/soup', 'https://shop.example/pan'],
    );
  });

  testPage('it is told to whoever does not see it', (tester) async {
    final semantics = tester.ensureSemantics();
    all
      ..list('ana', 'Groceries', ['Milk'], shared: ['bo'])
      ..text('ana', 'Soup', 'Leeks');
    await open(tester, place: 'n/n1');
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Groceries\n'))),
      isSemantics(isButton: true, isSelected: true),
    );
    expect(find.bySemanticsLabel(RegExp('Shared with Bo')), findsWidgets);
    expect(
      tester.getSemantics(find.byType(Checkbox)),
      isSemantics(label: 'Milk', hasCheckedState: true, isChecked: false),
    );
    expect(options('Milk'), findsOneWidget);
    semantics.dispose();
  });

  for (final locale in const [Locale('en'), Locale('zh')]) {
    testPage('large letters on a small phone, ${locale.languageCode}', (
      tester,
    ) async {
      final long = 'Something long to do ' * 6;
      final note = all.list(
        'bo',
        'A list with a rather long title that goes on',
        [long, 'https://example.org/${'long/' * 30}', 'Milk'],
        done: ['Milk'],
        shared: ['ana', 'cy'],
      );
      final text = all.text('ana', 'Soup', 'Leeks $long', shared: ['bo']);
      const small = Size(340, 640);
      await open(tester, size: small, locale: locale, text: 2);
      host.go('n/${note.id}');
      await tester.pumpAndSettle();
      final words = NoteStrings.forLocale(locale);
      await press(tester, find.byTooltip(words.whoHasIt));
      await press(tester, find.text(words.close));
      ana.fails['note.write'] = offline;
      host.go('n/${text.id}');
      await tester.pumpAndSettle();
      await tester.enterText(field('Leeks $long'), 'mine $long');
      await pauses(tester);
      expect(find.text(words.kept), findsOneWidget);
      text
        ..text = 'his $long'
        ..version = 'v1';
      ana.fails.clear();
      await press(tester, find.text(words.tryAgain));
      expect(find.text(words.parted), findsOneWidget);
      await press(tester, find.byTooltip(words.share));
      expect(tester.takeException(), isNull);
      await press(tester, find.text(words.close));
      await press(tester, find.text(words.takeTheirs));
    });
  }

  test('a line holds what the service takes, and nothing hidden', () {
    TextEditingValue put(TextInputFormatter to, String text) =>
        to.formatEditUpdate(
          TextEditingValue.empty,
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );
    expect(put(Lines(3), '👨‍👩‍👧bcd\nab').text, '👨‍👩\nab');
    expect(put(Lines(9), 'a\tb\u0000c\u0085\r\nd').text, 'a bc\nd');
    final most = MostBytes(6);
    expect(put(most, '紅燒').text, '紅燒');
    expect(put(most, '紅燒肉').text, '');
  });

  test('links in a text, each once and in short', () {
    final links = linksIn(
      '看 https://example.org/a。再 https://example.org/a, (http://b.example/)',
    );
    expect(
      [for (final link in links) shortOf(link)],
      ['example.org/a', 'b.example'],
    );
  });

  testWidgets('alone, as an app of the least shell', (tester) async {
    await tester.pumpWidget(const NotesAlone());
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('it asks for nothing until it is shown', (tester) async {
    final running = notesApp.start(
      Shell(who: FakeHousehold('ana'), backend: ana, host: host),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(ana.asked, isEmpty);
    expect(ana.following, 0);
    expect(running.loses, isFalse);
    unawaited(running.settle());
    running.stop();
    await tester.pump(const Duration(minutes: 1));
  });
}

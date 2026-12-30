// Chat as a person has it before them: what they see, press and type, in a
// home whose chat is made up.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show DebugSemanticsDumpOrder;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_chat/kuri_chat.dart';
import 'package:kuri_chat/src/parts.dart';
import 'package:kuri_chat/src/talk_view.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';
import 'package:wabisabi/theme/wab_theme.dart';

import '../example/main.dart';
import 'fake_chat.dart';

const offline = BackendError('unreachable', offline: true);

class Page {
  Page(this.tester, this.home, this.host);

  final WidgetTester tester;
  final FakeChat home;
  final FakeHost host;
  final who = FakeHousehold('ana');
  late final Running app;

  FakeChatBackend get ana => home.at('ana');

  Finder get field => find.byType(TextField).last;

  Future<void> write(String text) async {
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> press(LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> tap(Object what) async {
    await tester.tap(switch (what) {
      final Finder finder => finder,
      final String words => find.text(words),
      _ => throw ArgumentError(what),
    });
    await tester.pumpAndSettle();
  }

  /// Opens the menu of the message that says [text], and chooses [what].
  Future<void> choose(String text, String what) async {
    await tester.longPress(message(text).last);
    await tester.pumpAndSettle();
    await tap(
      find.byTooltip(what).evaluate().isEmpty ? what : find.byTooltip(what),
    );
  }
}

const wide = Size(1100, 800);
const narrow = Size(400, 800);

Future<Page> open(
  WidgetTester tester, {
  Size size = wide,
  double bar = 0,
  String place = '',
  Locale locale = const Locale('en'),
  TargetPlatform platform = TargetPlatform.linux,
  void Function(FakeChat home)? before,
  KuriApp app = chatApp,
  void Function(String dot)? tell,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final home = FakeChat();
  before?.call(home);
  final page = Page(tester, home, FakeHost(place: place));
  page.app = app.start(
    Shell(who: page.who, backend: page.ana, host: page.host),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: WabTheme.materialTheme(
        lightTheme: true,
      ).copyWith(platform: platform),
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => tell == null
          ? child!
          : WhoIs(tell: (_, dot) => tell(dot), child: child!),
      home: Scaffold(
        body: Row(
          children: [
            // A shell's bar, from the top of the page to its end.
            Semantics(
              container: true,
              label: 'the shell',
              child: SizedBox(width: bar, height: double.infinity),
            ),
            Expanded(child: Builder(builder: page.app.page)),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => running = null);
  running = page.app;
  return page;
}

/// What the test began.
Running? running;

/// A test of the page, which goes before the app is stopped, as in a shell.
///
/// Nobody has it read out, unless [semantics] says so: the focus goes where a
/// person writes on then, and stays where it was otherwise.
void shows(
  String what,
  Future<void> Function(WidgetTester tester) body, {
  bool semantics = false,
}) => testWidgets(what, semanticsEnabled: semantics, (tester) async {
  await body(tester);
  await tester.pumpWidget(const SizedBox());
  running?.stop();
});

/// Does [what], and sees that the field stays where it is in the order a
/// screen reader goes in. In a browser, one that is put elsewhere among those
/// beside it loses the keyboard, and what is typed next is lost.
Future<void> fieldStays(
  WidgetTester tester,
  Future<void> Function() what,
) async {
  List<List<int>> beside() => [
    for (
      SemanticsNode? n = tester.getSemantics(find.byType(EditableText)).parent;
      n != null;
      n = n.parent
    )
      [
        n.id,
        for (final child in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        ))
          child.id,
      ],
  ];
  final before = beside();
  await what();
  final now = beside();
  expect([for (final l in now) l.first], [for (final l in before) l.first]);
  for (final (i, l) in now.indexed) {
    expect(
      l.where(before[i].contains),
      before[i].where(l.contains),
      reason: 'the order of those in ${l.first}',
    );
  }
}

Finder message(String text) => find.descendant(
  of: find.byType(Said),
  matching: find.textContaining(text, findRichText: true),
);

void main() {
  late String direct;
  late String trip;

  /// Ana speaks with Bo, and with Bo, Cy and her agent in a group.
  void household(FakeChat home) {
    trip = home.group('Trip', ['bo', 'ana', 'cy', 'ana.helper']);
    home.say(trip, 'cy', 'where to?');
    direct = home.direct('ana', 'bo');
    home.say(direct, 'bo', 'hello');
  }

  shows('leaves a screen reader\'s field where it is', semantics: true, (
    tester,
  ) async {
    late String garden;
    final page = await open(
      tester,
      size: const Size(1200, 800),
      bar: 80,
      before: (home) {
        household(home);
        garden = home.group('Garden', ['ana', 'bo', 'ana.helper']);
      },
    );
    await page.tap('Garden');
    final field = find.byType(EditableText);
    await tester.tap(field);
    await fieldStays(tester, () async {
      await tester.enterText(field, '@');
      await tester.pumpAndSettle();
      expect(find.text('everyone'), findsOneWidget);
    });
    await fieldStays(tester, () async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('everyone'), findsNothing);
    });
    await fieldStays(tester, () async {
      page.home.say(garden, 'bo', 'anyone?');
      page.home.say(direct, 'bo', 'and here?');
      await tester.pumpAndSettle();
      expect(message('anyone?'), findsOneWidget);
    });
  });

  group('the page', () {
    shows('has the list beside the conversation where there is room', (
      tester,
    ) async {
      final page = await open(tester, before: household);
      expect(find.text('Nothing open'), findsOneWidget);
      expect(find.text('Cy: where to?'), findsOneWidget);
      await page.tap('Bo');
      expect(page.host.place.value, 'c/$direct');
      expect(message('hello'), findsOneWidget);
      expect(find.text('Trip'), findsOneWidget, reason: 'the list is there');
      await page.tap('Trip');
      expect(message('where to?'), findsOneWidget);
      expect(find.text('4 people'), findsOneWidget);
    });

    shows('has one at a time where there is not, and a way back', (
      tester,
    ) async {
      final page = await open(tester, size: narrow, before: household);
      await page.tap('Bo');
      expect(message('hello'), findsOneWidget);
      expect(find.text('Trip'), findsNothing);
      await page.tap(find.byTooltip('Back'));
      expect(page.host.place.value, '');
      expect(find.text('Trip'), findsOneWidget);
    });

    shows('leads back to the list from a place come to from outside', (
      tester,
    ) async {
      late String id;
      final page = await open(
        tester,
        size: narrow,
        before: (home) {
          household(home);
          id = direct;
        },
      );
      page.host.go('c/$id', replace: true);
      await tester.pumpAndSettle();
      await page.tap(find.byTooltip('Back'));
      expect(page.host.place.value, '');
    });

    shows('says so where there is no such conversation', (tester) async {
      final page = await open(tester, place: 'c/none', before: household);
      expect(find.text('Not here'), findsOneWidget);
      page.host.go('with/%');
      await tester.pumpAndSettle();
      expect(find.text('Nothing open'), findsOneWidget);
    });

    shows('finds one that is not in the list yet', (tester) async {
      late String old;
      await open(
        tester,
        place: 'c/group_1',
        before: (home) {
          home.perPage = 1;
          old = home.group('Old', ['ana', 'bo']);
          household(home);
        },
      );
      expect(old, 'group_1');
      expect(find.text('Nothing said yet'), findsOneWidget);
    });

    shows('is in the language of the app', (tester) async {
      final page = await open(
        tester,
        locale: const Locale('zh'),
        before: household,
      );
      expect(find.text('聊天'), findsOneWidget);
      await page.tap('Trip');
      expect(find.text('Ana 的助手'), findsNothing);
      await page.tap(find.byTooltip('这里有谁'));
      expect(find.text('Ana 的助手'), findsOneWidget);
      expect(find.text('群主'), findsOneWidget);
    });

    shows('says why there is nothing, and asks again', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          home.at('ana').fails['chat.list'] = const BackendError('not_member');
        },
      );
      expect(find.textContaining('isn\'t paired'), findsOneWidget);
      page.ana.fails['chat.list'] = const BackendError('denied');
      await page.tap('Try again');
      expect(find.textContaining('does not include chat'), findsOneWidget);
      page.ana.fails.clear();
      await page.tap('Try again');
      expect(find.text('Trip'), findsOneWidget);

      page.ana.end('too_many_streams');
      await tester.pumpAndSettle();
      expect(find.textContaining('too many places'), findsOneWidget);
      expect(find.text('Trip'), findsOneWidget);
      await page.tap('Go on here');
      expect(page.ana.following, 1);
      expect(find.textContaining('too many places'), findsNothing);
    });
  });

  group('writing', () {
    shows('sends with Enter, and begins a line with Shift and Enter', (
      tester,
    ) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      await page.write('one');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await page.press(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(page.ana.count('chat.say'), 0);
      await page.press(LogicalKeyboardKey.enter);
      expect(page.ana.count('chat.say'), 1);
      expect(message('one'), findsOneWidget);
      expect(tester.widget<TextField>(page.field).controller!.text, '');
      await page.write('   ');
      await page.press(LogicalKeyboardKey.enter);
      expect(page.ana.count('chat.say'), 1, reason: 'nothing to say');
    });

    for (final aloud in [false, true]) {
      shows(
        aloud
            ? 'leaves the focus on the button for who has the page read out'
            : 'goes on after the button that sends',
        semantics: aloud,
        (tester) async {
          final page = await open(tester, before: household);
          bool writes() =>
              tester.widget<TextField>(page.field).focusNode!.hasFocus;
          await page.tap('Bo');
          expect(writes(), !aloud);
          await page.write('one');
          FocusManager.instance.primaryFocus?.unfocus();
          await page.tap(find.byTooltip('Send'));
          expect(page.ana.count('chat.say'), 1);
          expect(writes(), !aloud);
        },
      );
    }

    shows('leaves Enter to the input method that puts a word together', (
      tester,
    ) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      await tester.showKeyboard(page.field);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'ni hao',
          selection: TextSelection.collapsed(offset: 6),
          composing: TextRange(start: 0, end: 6),
        ),
      );
      await tester.pump();
      await page.press(LogicalKeyboardKey.enter);
      expect(page.ana.count('chat.say'), 0);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '你好',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      await tester.pump();
      await page.press(LogicalKeyboardKey.enter);
      expect(message('你好'), findsOneWidget);
    });

    shows('does not call up the keyboard on a phone by itself', (tester) async {
      final page = await open(
        tester,
        size: narrow,
        platform: TargetPlatform.iOS,
        before: household,
      );
      await page.tap('Bo');
      expect(tester.testTextInput.isVisible, isFalse);
    });

    shows('has Enter begin a line on a phone, where a button sends', (
      tester,
    ) async {
      final page = await open(
        tester,
        size: narrow,
        platform: TargetPlatform.android,
        before: household,
      );
      await page.tap('Bo');
      await page.write('one');
      await page.press(LogicalKeyboardKey.enter);
      expect(page.ana.count('chat.say'), 0);
      await page.tap(find.byTooltip('Send'));
      expect(page.ana.count('chat.say'), 1);
    });

    shows('calls the one picked, and nobody by letters alone', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Trip');
      await page.write('@');
      expect(find.byType(Card), findsOneWidget);
      expect(find.text('everyone'), findsOneWidget);
      expect(find.widgetWithText(Card, 'Ana'), findsNothing);
      await page.press(LogicalKeyboardKey.arrowDown);
      await page.press(LogicalKeyboardKey.enter);
      expect(tester.widget<TextField>(page.field).controller!.text, '@Cy ');
      expect(find.byType(Card), findsNothing);
      await page.write('@Cy and @Bo');
      await page.press(LogicalKeyboardKey.escape);
      await page.press(LogicalKeyboardKey.enter);
      expect(page.ana.last('chat.say')['blocks'], [
        {'type': 'mention', 'dot': 'cy'},
        {'type': 'text', 'text': ' and @Bo'},
      ]);
    });

    shows('keeps what was not sent, and the list says so', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      await page.write('half a');
      await page.tap('Trip');
      expect(find.text('Not sent: half a'), findsOneWidget);
      expect(tester.widget<TextField>(page.field).controller!.text, '');
      await page.tap('Bo');
      expect(tester.widget<TextField>(page.field).controller!.text, 'half a');
      await tester.pump(const Duration(seconds: 1));
      expect(page.host.store.keys, ['draft/$direct']);
    });

    shows('says that something is too long, and keeps it', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      final long = '長' * 40000;
      await page.write(long);
      await page.press(LogicalKeyboardKey.enter);
      expect(find.text('That is too long for one message.'), findsOneWidget);
      expect(page.ana.count('chat.say'), 0);
      expect(tester.widget<TextField>(page.field).controller!.text, long);
    });

    shows('shows what the home would not have, to send or discard', (
      tester,
    ) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      page.ana.fails['chat.say'] = const BackendError('bad_content');
      await page.write('no');
      await page.press(LogicalKeyboardKey.enter);
      await page.write('way');
      await page.press(LogicalKeyboardKey.enter);
      expect(find.textContaining('Not sent. Chat does not'), findsNWidgets(2));
      expect(page.app.loses, isTrue);
      page.ana.fails.clear();
      // The newest is the first in the tree.
      await page.tap(find.text('Try again').last);
      expect(page.ana.last('chat.say')['blocks'], [
        {'type': 'text', 'text': 'no'},
      ]);
      await page.tap('Discard');
      expect(find.textContaining('Not sent.'), findsNothing);
      expect(page.app.loses, isFalse);
    });
  });

  group('messages', () {
    shows('who speaks or is called can be asked about', (tester) async {
      final told = <String>[];
      final page = await open(
        tester,
        tell: told.add,
        before: (home) {
          household(home);
          home.say(
            trip,
            'bo',
            '',
            blocks: [
              {'type': 'mention', 'dot': 'cy'},
              {'type': 'text', 'text': ' look'},
            ],
          );
        },
      );
      page.host.go('c/$trip');
      await tester.pumpAndSettle();
      final row = find.ancestor(
        of: message('look'),
        matching: find.byType(MessageRow),
      );
      await tester.tap(find.descendant(of: row, matching: find.byType(Sign)));
      await tester.tap(find.descendant(of: row, matching: find.text('Bo')));
      await tester.tapOnText(
        find.textRange.ofSubstring('@Cy', descendentOf: row),
      );
      expect(told, ['bo', 'bo', 'cy']);
      told.clear();
      await tester.tap(find.byTooltip('Who is here'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(ListTile), matching: find.text('Cy')),
      );
      expect(told, ['cy']);
    });

    shows('the shell may offer something where the new ones begin', (
      tester,
    ) async {
      final asked = <(String, int)>[];
      final app = chatWith(
        contracts: const {'sum/1'},
        atNew: (shell) =>
            (context, conversation, fresh) => fresh < 2
            ? null
            : TextButton(
                onPressed: () => asked.add((conversation, fresh)),
                child: const Text('Sum up'),
              ),
      );
      expect(app.contracts, {...chatApp.contracts, 'sum/1'});
      final page = await open(
        tester,
        size: narrow,
        app: app,
        before: household,
      );
      await page.tap('Bo');
      expect(find.text('New'), findsOneWidget);
      expect(find.text('Sum up'), findsNothing, reason: 'one is not enough');
      page.home.say(direct, 'bo', 'and one more');
      await tester.pumpAndSettle();
      await page.tap('Sum up');
      expect(asked, [(direct, 2)]);
    });

    shows('are read when they are before the person\'s eyes', (tester) async {
      final page = await open(tester, before: household);
      expect(page.host.count, 2);
      page.host.seen.value = false;
      page.host.go('c/$direct');
      await tester.pumpAndSettle();
      expect(page.ana.count('chat.read'), 0, reason: 'they look elsewhere');
      page.host.seen.value = true;
      await tester.pumpAndSettle();
      expect(page.ana.count('chat.read'), 1);
      expect(page.host.count, 1);
      expect(find.text('New'), findsOneWidget, reason: 'where they begin');
    });

    shows('are gone back to when a place names one of them', (tester) async {
      final said = <String>[];
      for (final size in [wide, narrow]) {
        said.clear();
        final page = await open(
          tester,
          size: size,
          before: (home) {
            household(home);
            home.perPage = 100;
            for (var i = 0; i < 1200; i++) {
              // Of every height, the longest higher than the page.
              final more = i % 97 == 0 ? ' and more' * 400 : ' word' * (i % 40);
              said.add(home.say(direct, 'bo', 'line $i.$more'));
            }
          },
        );
        for (final i in [3, 700, 1198, 400, 0]) {
          final read = page.ana.count('chat.read');
          page.host.go('c/$direct/m/${said[i]}');
          await tester.pumpAndSettle();
          final row = tester.getRect(message('line $i.'));
          expect(
            row.overlaps(tester.getRect(find.byType(ListView).last)),
            true,
          );
          expect(page.host.place.value, 'c/$direct', reason: 'named again');
          if (i < 1000) {
            expect(page.ana.count('chat.read'), read, reason: 'not the newest');
          }
        }
        // It goes a hundred at a time, and asks for each once.
        expect(page.ana.count('chat.messages'), lessThan(16));
        await tester.pump(const Duration(seconds: 3));
        await page.tap('To the newest');
        expect(message('line 1199.'), findsOneWidget);
        page.app.stop();
        await tester.pumpWidget(const SizedBox());
      }
    });

    shows('are told where the one named is not there, or not answered for', (
      tester,
    ) async {
      final page = await open(tester, before: household);
      page.host.go('c/$direct/m/nobody');
      await tester.pumpAndSettle();
      expect(find.text('That message is not here any more.'), findsOneWidget);
      expect(page.host.place.value, 'c/$direct');
    });

    shows('are not looked for where a place names none', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          for (var i = 0; i < 120; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      page.host.go('c/$direct/m/');
      await tester.pumpAndSettle();
      expect(message('line 119'), findsOneWidget);
      expect(page.ana.count('chat.messages'), 1);
      page.host.go('c/m/$direct');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(page.ana.last('chat.get')['conversation'], 'm/$direct');
    });

    shows('are gone to past one of a hundred screens', (tester) async {
      late String first;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          home.perPage = 100;
          first = home.say(direct, 'bo', 'the first');
          home.say(direct, 'bo', 'a\n' * 4000);
          for (var i = 0; i < 500; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      page.host.go('c/$direct/m/$first');
      await tester.pumpAndSettle();
      expect(message('the first'), findsOneWidget);
    });

    shows('are looked for as long as the person waits', (tester) async {
      late String first;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          first = home.say(direct, 'bo', 'the first');
          for (var i = 0; i < 300; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      final hold = page.ana.holds['chat.messages'] = Completer();
      page.host.go('c/$direct/m/$first');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Looking for the message…'), findsNothing);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Looking for the message…'), findsOneWidget);
      await tester.tap(find.byTooltip('Stop looking'));
      await tester.pump();
      expect(find.text('Looking for the message…'), findsNothing);
      expect(page.host.place.value, 'c/$direct', reason: 'named again');
      page.ana.holds.clear();
      hold.complete();
      await tester.pumpAndSettle();
      expect(message('line 299'), findsOneWidget);
    });

    shows('are gone to though they are of the most unlike heights', (
      tester,
    ) async {
      for (final long in [
        // The newest long and all before them short, and the other way round.
        (int i) => i > 196,
        (int i) => i < 20,
        (int i) => i > 90 && i < 95,
      ]) {
        final said = <String>[];
        final page = await open(
          tester,
          before: (home) {
            household(home);
            for (var i = 0; i < 200; i++) {
              final more = long(i) ? ' and more' * 1500 : '';
              said.add(home.say(direct, 'bo', 'line $i.$more'));
            }
          },
        );
        for (final i in [160, 10, 199, 92, 40, 197]) {
          page.host.go('c/$direct/m/${said[i]}');
          await tester.pumpAndSettle();
          expect(message('line $i.'), findsOneWidget, reason: '$i');
        }
        page.app.stop();
        await tester.pumpWidget(const SizedBox());
      }
    });

    shows('are gone to past what is on its way', (tester) async {
      late String old;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          old = home.say(direct, 'bo', 'the old one');
          for (var i = 0; i < 60; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      page.ana.fails['chat.say'] = const BackendError('bad_content');
      await tester.enterText(find.byType(TextField), 'long ' * 900);
      await tester.pump();
      await page.tap(find.byTooltip('Send'));
      page.host.go('c/$direct/m/$old');
      await tester.pumpAndSettle();
      expect(message('the old one'), findsOneWidget);
    });

    shows('are not gone to once the person went on', (tester) async {
      late String first;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          first = home.say(direct, 'bo', 'the first');
          for (var i = 0; i < 300; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      final hold = page.ana.holds['chat.messages'] = Completer();
      page.host.go('c/$direct/m/$first');
      await tester.pump();
      page.host.go('c/$direct');
      page.ana.holds.clear();
      hold.complete();
      await tester.pumpAndSettle();
      expect(message('line 299'), findsOneWidget);
      expect(message('the first'), findsNothing);

      // Elsewhere while it is looked for: it is gone to when they are back.
      final other = page.ana.holds['chat.messages'] = Completer();
      page.host.go('c/$direct/m/$first');
      await tester.pump();
      page.host.seen.value = false;
      page.ana.holds.clear();
      other.complete();
      await tester.pumpAndSettle();
      expect(page.host.place.value, 'c/$direct/m/$first');
      page.host.seen.value = true;
      await tester.pumpAndSettle();
      expect(message('the first'), findsOneWidget);
      expect(page.host.place.value, 'c/$direct');
      await tester.pump(const Duration(seconds: 3));
    });

    shows('are gone to among those that wait below', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          for (var i = 0; i < 60; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      final list = find.byType(ListView).last;
      await tester.drag(list, const Offset(0, 1500));
      await tester.pumpAndSettle();
      final since = [
        for (var i = 60; i < 100; i++) page.home.say(direct, 'bo', 'line $i'),
      ];
      await tester.pumpAndSettle();
      expect(find.text('40 new messages'), findsOneWidget);
      page.host.go('c/$direct/m/${since[5]}');
      await tester.pumpAndSettle();
      expect(message('line 65'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    shows('are gone to at once when another was given up', (tester) async {
      late String first, recent;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          first = home.say(direct, 'bo', 'the first');
          for (var i = 0; i < 300; i++) {
            recent = home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      page.ana.fails['chat.messages'] = const BackendError(
        'rate_limited',
        retryAfter: Duration(seconds: 30),
      );
      page.host.go('c/$direct/m/$first');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byTooltip('Stop looking'));
      await tester.pump();
      page.host.go('c/$direct/m/$recent');
      await tester.pump();
      await tester.pump();
      expect(find.text('Looking for the message…'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      expect(page.host.place.value, 'c/$direct', reason: 'it is there');
      page.ana.fails.clear();
      await tester.pumpAndSettle(const Duration(seconds: 31));
      expect(message('line 299'), findsOneWidget);
    });

    shows('are gone to though all is read again meanwhile', (tester) async {
      late String first;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          first = home.say(direct, 'bo', 'the first');
          for (var i = 0; i < 300; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      final talk = tester.widget<TalkView>(find.byType(TalkView)).talk;
      page.host.go('c/$direct/m/$first');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 5));
        if (talk.messages.any((m) => m.id == first)) break;
      }
      expect(page.host.place.value, 'c/$direct/m/$first');
      talk.forget();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(message('the first'), findsOneWidget);
      expect(page.host.place.value, 'c/$direct');
      await tester.pump(const Duration(seconds: 3));
    });

    shows('are told of when the home does not answer', (tester) async {
      late String first;
      final page = await open(
        tester,
        before: (home) {
          household(home);
          first = home.say(direct, 'bo', 'the first');
          for (var i = 0; i < 300; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      page.ana.fails['chat.messages'] = const BackendError(
        'unreachable',
        offline: true,
      );
      final asked = page.ana.count('chat.messages');
      page.host.go('c/$direct/m/$first');
      await tester.pump(const Duration(seconds: 1));
      expect(page.host.place.value, 'c/$direct/m/$first');
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(page.host.place.value, 'c/$direct', reason: 'after three more');
      expect(page.ana.count('chat.messages'), greaterThanOrEqualTo(asked + 4));
      expect(find.byType(SnackBar), findsOneWidget);
      page.ana.fails.clear();
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    shows('wait below while the person reads further up', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          for (var i = 0; i < 60; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      expect(message('line 59'), findsOneWidget);
      final list = find.byType(ListView).last;
      await tester.drag(list, const Offset(0, 500));
      await tester.pumpAndSettle();
      final some = message('line 45');
      final at = tester.getTopLeft(some);
      final read = page.ana.count('chat.read');
      page.home
        ..say(direct, 'bo', 'more')
        ..say(direct, 'bo', 'and more');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(some), at, reason: 'nothing moved');
      expect(page.ana.count('chat.read'), read);
      await page.tap('2 new messages');
      expect(message('and more'), findsOneWidget);
      expect(page.ana.count('chat.read'), read + 1);
      expect(page.host.count, 1);
      expect(find.byType(ActionChip), findsNothing);
    });

    shows('come from further back as the person goes there', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          home.perPage = 10;
          for (var i = 0; i < 30; i++) {
            home.say(direct, 'bo', 'line $i');
          }
        },
      );
      await page.tap('Bo');
      final list = find.byType(ListView).last;
      for (var i = 0; i < 6; i++) {
        await tester.drag(list, const Offset(0, 1500));
        await tester.pumpAndSettle();
      }
      expect(message('hello'), findsOneWidget);
      expect(find.text('This is where it begins.'), findsOneWidget);
    });

    shows('are answered, reacted to, changed and taken back', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      await page.choose('hello', 'Answer');
      expect(find.text('Answering Bo'), findsOneWidget);
      await page.write('hi');
      await page.press(LogicalKeyboardKey.enter);
      expect(page.ana.last('chat.say')['reply_to'], isNotNull);
      expect(find.text('Bo: hello'), findsOneWidget);
      expect(find.text('Answering Bo'), findsNothing);

      await page.choose('hello', 'React with 🎉');
      expect(find.text('🎉 1'), findsOneWidget);
      await page.tap('🎉 1');
      expect(find.text('🎉 1'), findsNothing);

      await tester.longPress(message('hello').first);
      await tester.pumpAndSettle();
      expect(find.text('Change'), findsNothing, reason: 'it is Bo\'s');
      expect(find.text('Take back'), findsNothing);
      await page.tap('Copy');

      await page.write('a draft');
      await page.choose('hi', 'Change');
      final field = tester.widget<TextField>(page.field).controller!;
      expect(field.text, 'hi');
      await page.write('hi there');
      page.ana.fails['chat.edit'] = offline;
      await page.press(LogicalKeyboardKey.enter);
      expect(find.text('Chat can\'t be reached right now.'), findsOneWidget);
      expect(field.text, 'hi there', reason: 'nothing is lost');
      page.ana.fails.clear();
      await page.press(LogicalKeyboardKey.enter);
      expect(message('hi there  changed'), findsOneWidget);
      expect(field.text, 'a draft', reason: 'as it was before');

      await page.choose('hi there', 'Take back');
      expect(find.text('Took this message back.'), findsOneWidget);
    });

    shows('say where a link leads that has a name before its host', (
      tester,
    ) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          for (final url in [
            'https://bank.example@other.example/',
            'https://plain.example/',
            'mailto:cy@example.org',
            'mailto:?bcc=cy@example.org',
          ]) {
            home.say(
              direct,
              'bo',
              '',
              blocks: [
                {'type': 'link', 'url': url},
              ],
            );
          }
        },
      );
      await page.tap('Bo');
      String said(String of) =>
          tester.widget<RichText>(message(of)).text.toPlainText();
      expect(
        said('bank.example'),
        'https://bank.example@other.example/ (other.example)',
      );
      expect(said('plain.example'), 'https://plain.example/');
      Future<void> press(String words) => tester.tapOnText(
        find.textRange.ofSubstring(words, descendentOf: find.byType(Said)),
      );
      await press('mailto:cy');
      expect(page.host.links, [Uri.parse('mailto:cy@example.org')]);
      var pressed = false;
      tester.widget<RichText>(message('bcc')).text.visitChildren((span) {
        pressed |= span is TextSpan && span.recognizer != null;
        return true;
      });
      expect(pressed, isFalse, reason: 'it is to nobody that is told');
    });

    shows('keep their menu open while others write', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      await tester.longPress(message('hello').first);
      await tester.pumpAndSettle();
      page.home.say(direct, 'bo', 'and another');
      await tester.pumpAndSettle();
      expect(message('and another'), findsOneWidget);
      await page.tap('Answer');
      expect(find.text('Answering Bo'), findsOneWidget);
    });

    shows('open links by the shell, and say where they lead', (tester) async {
      final page = await open(
        tester,
        before: (home) {
          household(home);
          home.say(
            direct,
            'bo',
            '',
            blocks: [
              {
                'type': 'link',
                'url': 'https://example.org/a',
                'text': 'https://bank.example',
              },
              {'type': 'link', 'url': 'javascript:alert(1)', 'text': 'press'},
              {'type': 'hologram', 'of': 'a cat'},
            ],
          );
        },
      );
      await page.tap('Bo');
      final said = message('bank.example');
      final text = tester.widget<RichText>(said).text;
      expect(
        text.toPlainText(),
        'https://bank.example (example.org)press'
        '[something this version cannot show]',
      );
      await tester.tapOnText(
        find.textRange.ofSubstring(
          'bank.example',
          descendentOf: find.byType(Said),
        ),
      );
      expect(page.host.links, [Uri.parse('https://example.org/a')]);
      final spans = <String>[];
      text.visitChildren((span) {
        if (span case TextSpan(recognizer: _?, text: final said?)) {
          spans.add(said);
        }
        return true;
      });
      expect(spans, ['https://bank.example']);
    });

    shows('can be reached by the keys alone', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Bo');
      final more = find.byTooltip('More');
      final node = Focus.of(
        tester.element(
          find.descendant(of: more, matching: find.byIcon(Icons.more_horiz)),
        ),
      );
      node.requestFocus();
      await tester.pumpAndSettle();
      await page.press(LogicalKeyboardKey.enter);
      expect(find.text('Answer'), findsOneWidget);
    });
  });

  group('people', () {
    shows('one is talked to, several are a group', (tester) async {
      final page = await open(tester);
      expect(find.text('No conversations yet'), findsOneWidget);
      await page.tap(find.byTooltip('New conversation'));
      expect(find.text('Ana\'s agent'), findsOneWidget);
      await page.tap('Cy');
      await page.tap('Talk');
      expect(page.host.place.value, 'c/direct_ana_cy');

      await page.tap(find.byTooltip('New conversation'));
      await page.tap('Bo');
      await page.tap(find.widgetWithText(CheckboxListTile, 'Cy'));
      final make = find.widgetWithText(FilledButton, 'Make a group');
      expect(tester.widget<FilledButton>(make).enabled, isFalse);
      await page.write('Garden');
      await page.tap(make);
      expect(page.home.conversations.values.last.name, 'Garden');
      expect(find.text('3 people'), findsOneWidget);
    });

    shows('are found by name', (tester) async {
      final page = await open(tester);
      await page.tap(find.byTooltip('New conversation'));
      await page.write('help');
      await tester.pumpAndSettle();
      expect(find.text('Helper'), findsOneWidget);
      expect(find.text('Bo'), findsNothing);
      await page.write('zed');
      await tester.pumpAndSettle();
      expect(find.text('Nobody by that name.'), findsOneWidget);
    });

    const cut = 'There are more. Write more of the name to find them.';

    shows('are said to be more where the list is cut', (tester) async {
      final page = await open(tester);
      page.who
        ..most = 1
        ..pages = false;
      await page.tap(find.byTooltip('New conversation'));
      expect(find.widgetWithText(CheckboxListTile, 'Bo'), findsOneWidget);
      expect(find.widgetWithText(CheckboxListTile, 'Cy'), findsNothing);
      expect(find.text(cut), findsOneWidget);
      await page.write('cy');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(CheckboxListTile, 'Cy'), findsOneWidget);
      expect(find.text(cut), findsNothing);
    });

    shows('are given a page at a time where there are pages', (tester) async {
      final page = await open(tester);
      page.who.most = 2;
      await page.tap(find.byTooltip('New conversation'));
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      expect(find.text(cut), findsNothing);
      await page.tap(find.widgetWithText(TextButton, 'More'));
      expect(find.byType(CheckboxListTile), findsNWidgets(3));
      expect(find.widgetWithText(TextButton, 'More'), findsNothing);
      expect(find.text(cut), findsNothing);
    });

    shows('all in it already are not all there are', (tester) async {
      final page = await open(
        tester,
        before: (home) => trip = home.group('Trip', ['ana', 'bo']),
      );
      page.who.most = 1;
      await page.tap('Trip');
      await page.tap(find.byTooltip('Who is here'));
      await page.tap('Add people');
      // Bo is the first page, and in it.
      expect(find.text('There is nobody else here yet.'), findsNothing);
      await page.tap(find.widgetWithText(TextButton, 'More'));
      expect(find.widgetWithText(CheckboxListTile, 'Cy'), findsOneWidget);
      await page.tap('Cancel');

      page.who.pages = false;
      await page.tap('Add people');
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text(cut), findsOneWidget);
    });

    shows('are begun with by the first word, not by the place', (tester) async {
      final page = await open(tester, place: 'with/cy');
      expect(page.home.conversations, isEmpty);
      page.ana.fails['chat.direct'] = offline;
      await page.write('hey');
      await page.press(LogicalKeyboardKey.enter);
      expect(find.text('Chat can\'t be reached right now.'), findsOneWidget);
      expect(
        tester.widget<TextField>(page.field).controller!.text,
        'hey',
        reason: 'what was written is there again',
      );
      page.ana.fails.clear();
      await page.press(LogicalKeyboardKey.enter);
      expect(message('hey'), findsOneWidget);
      expect(page.host.store, isEmpty);
      expect(tester.widget<TextField>(page.field).focusNode!.hasFocus, isTrue);
      expect(find.byType(ListTile), findsOneWidget);
      expect(tester.widget<ListTile>(find.byType(ListTile)).selected, isTrue);
    });

    shows('are begun with an agent known for whose it is', (tester) async {
      await open(tester, place: 'with/ana.helper');
      expect(find.text('Helper'), findsOneWidget);
      expect(find.text('Ana\'s agent'), findsOneWidget);
    });

    shows('are not begun with nobody', (tester) async {
      final page = await open(tester, place: 'with/zed', size: narrow);
      expect(find.text('Not here'), findsOneWidget);
      expect(
        find.text('There is nobody here that this leads to.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      await page.tap(find.byTooltip('Back'));
      expect(find.text('Not here'), findsNothing);
    });

    shows('join a group, and leave it', (tester) async {
      final page = await open(
        tester,
        before: (home) => trip = home.group('Trip', ['ana', 'bo']),
      );
      await page.tap('Trip');
      await page.tap(find.byTooltip('Who is here'));
      await page.tap('Add people');
      expect(find.widgetWithText(CheckboxListTile, 'Bo'), findsNothing);
      await page.tap('Cy');
      await page.tap(find.widgetWithText(FilledButton, 'Add people'));
      expect(page.home.conversations[trip]!.members, {'ana', 'bo', 'cy'});
      await page.tap(find.byTooltip('Take Bo out'));
      expect(page.home.conversations[trip]!.members, {'ana', 'cy'});
      await page.tap('Leave');
      await page.tap(find.widgetWithText(FilledButton, 'Leave'));
      expect(page.home.conversations[trip]!.members, {'cy'});
      expect(find.text('No conversations yet'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    shows('are taken out by the keeper alone', (tester) async {
      final page = await open(tester, before: household);
      await page.tap('Trip');
      await page.tap(find.byTooltip('Who is here'));
      expect(find.byTooltip('Take Cy out'), findsNothing);
      await page.tap('Close');
      await page.tap('Bo');
      await page.tap(find.byTooltip('Who is here'));
      expect(find.text('Leave'), findsNothing, reason: 'it is no group');
    });
  });

  testWidgets('tells of a message before the page was ever shown', (
    tester,
  ) async {
    final home = FakeChat();
    household(home);
    final host = FakeHost()..seen.value = false;
    final app = chatApp.start(
      Shell(who: FakeHousehold('ana'), backend: home.at('ana'), host: host),
    );
    await tester.pump();
    home.say(direct, 'bo', 'are you there?');
    await tester.pump();
    expect(host.notices.values.single.title, 'Bo');
    expect(host.notices.values.single.body, 'are you there?');
    expect(host.notices.values.single.place, 'c/$direct');
    app.stop();
    await tester.pump(const Duration(minutes: 1));
  });

  shows('has at its top what a shell puts there', (tester) async {
    final told = <Among>[];
    final app = chatWith(
      atTop: (shell) => (context, among) {
        if (among.group) return null;
        return IconButton(
          tooltip: 'Call',
          onPressed: () => told.add(among),
          icon: const Icon(Icons.call),
        );
      },
    );
    final page = await open(tester, app: app, before: household);
    await page.tap('Trip');
    expect(find.byTooltip('Call'), findsNothing);
    await page.tap('Bo');
    await page.tap(find.byTooltip('Call'));
    expect(told.single.conversation, direct);
    expect(told.single.others, ['bo']);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
  });

  shows('has under a message what a shell shows of its addresses', (t) async {
    final pressed = <Uri>[], asked = <Uri>{};
    final app = chatWith(
      ofLink: (shell) => (context, link) {
        asked.add(link);
        if (link.host != 'ours.example') return null;
        return TextButton(
          onPressed: () => pressed.add(link),
          child: Text('of ${link.path}'),
        );
      },
    );
    Map<String, Object?> link(String url) => {'type': 'link', 'url': url};
    Map<String, Object?> text(String text) => {'type': 'text', 'text': text};
    final page = await open(
      t,
      app: app,
      before: (home) {
        household(home);
        home
          ..say(
            direct,
            'bo',
            '',
            blocks: [
              text('look: '),
              link('https://ours.example/a'),
              text(' '),
              link('https://ours.example/a'),
              text(' '),
              link('https://other.example/b'),
            ],
          )
          ..say(
            direct,
            'bo',
            '',
            blocks: [
              for (var i = 0; i < 6; i++) link('https://ours.example/n$i'),
            ],
          )
          ..say(
            direct,
            'bo',
            '',
            blocks: [
              {...link('https://ours.example/worded'), 'text': 'not yet'},
              {...link('javascript:alert(1)'), 'text': 'press'},
            ],
          )
          ..change(
            direct,
            home.say(direct, 'bo', 'before'),
            (m) => m
              ..blocks = [
                link('https://ours.example/two'),
                text(' '),
                link('https://ours.example/three'),
              ]
              ..edits += 1,
          )
          ..say(
            direct,
            'ana',
            '',
            blocks: [link('https://ours.example/alone')],
          );
      },
    );
    await page.tap('Bo');
    expect(asked, contains(Uri.parse('https://other.example/b')));
    expect(asked, isNot(contains(Uri.parse('javascript:alert(1)'))));
    // With words of its own, it says those.
    expect(message('not yet'), findsOne);
    expect(find.text('of /worded'), findsOne);
    // Two and a space are no more than two, changed or not.
    expect(find.text('of /two'), findsOne);
    expect(message('https://ours.example/two'), findsNothing);
    expect(message('https://ours.example/three'), findsNothing);
    expect(message('changed'), findsOne);
    expect(find.text('of /a'), findsOneWidget);
    expect(find.textContaining('look: https://ours.example/a'), findsOne);
    expect(find.textContaining('of /b'), findsNothing);
    // It says nothing else, so its address is not said too.
    expect(find.text('of /alone'), findsOneWidget);
    expect(message('https://ours.example/alone'), findsNothing);
    // Not all of many, and then they are said.
    expect(find.text('of /n3'), findsOneWidget);
    expect(find.text('of /n4'), findsNothing);
    expect(find.textContaining('https://ours.example/n5'), findsOne);
    await page.tap('of /alone');
    expect(pressed.single, Uri.parse('https://ours.example/alone'));
    // One that was taken back has none.
    await t.longPress(find.text('of /alone'));
    await t.pumpAndSettle();
    await page.tap('Take back');
    expect(find.text('of /alone'), findsNothing);
  });

  shows('has in the menu of a message what a shell puts there', (tester) async {
    final told = <MeantMessage>[], asked = <String>[];
    final app = chatWith(
      withMessage: (shell) => (context, meant) {
        asked.add(meant.message);
        return [
          if (meant.by != 'ana')
            (
              icon: Icons.flag_outlined,
              label: 'Keep',
              onPressed: () => told.add(meant),
            ),
        ];
      },
    );
    late String theirs, mine;
    final page = await open(
      tester,
      app: app,
      before: (home) {
        household(home);
        theirs = home.say(direct, 'bo', 'milk\nand bread');
        mine = home.say(direct, 'ana', 'mine');
      },
    );
    await page.tap('Bo');
    await page.choose('milk\nand bread', 'Keep');
    expect(told.single, (
      conversation: direct,
      message: theirs,
      by: 'bo',
      text: 'milk\nand bread',
    ));
    await tester.longPress(message('mine').first);
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Keep'), findsNothing);

    // Of one that was taken back nothing is left to do something with.
    expect(asked, contains(mine));
    await page.tap('Take back');
    asked.clear();
    await tester.longPress(find.text('Took this message back.').first);
    await tester.pumpAndSettle();
    expect(find.text('Answer'), findsOneWidget);
    expect(asked, isNot(contains(mine)));
  });

  testWidgets('it runs as a program by itself', (tester) async {
    await tester.pumpWidget(const ChatAlone());
    await tester.pumpAndSettle();
    expect(find.text('Family'), findsWidgets);
    // And stops with it.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}

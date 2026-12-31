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
import 'package:kuri_home/home_app.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart'
    show FaultCode, LinkClient, LinkError, PeerAddr;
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

  testWidgets('how full the depot is stands over it, where it says so', (
    tester,
  ) async {
    Future<FakeClient> open(Map<String, Object> more) async {
      final client = FakeClient({'kinds': golden('kinds'), ...more});
      final front = Front();
      await tester.runAsync(() => front.openOn(Depot(client)));
      await tester.pumpWidget(KuriPub(key: UniqueKey(), front: front));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      return client;
    }

    await open({'space': golden('space')});
    expect(
      find.text('3.0 TiB kept here · 700.0 GiB free of 11.0 TiB'),
      findsOne,
    );
    await open({'space': golden('space_unsaid')});
    expect(find.text('3.0 TiB kept here'), findsOne);
    for (final no in [
      FaultCode.methodNotFound,
      FaultCode.denied,
      FaultCode.app,
    ]) {
      await open({'space': LinkError(fault: no, message: 'no')});
      expect(find.textContaining('kept here'), findsNothing);
      expect(find.textContaining('could not be read'), findsNothing);
      expect(find.text('mod.bg3  3'), findsOne);
    }
  });

  testWidgets('what the depot cannot read is said, and asked for again', (
    tester,
  ) async {
    final client = FakeClient({
      'kinds': golden('kinds'),
      'list': golden('list'),
    });
    final front = Front();
    await tester.runAsync(() => front.openOn(Depot(client)));
    await tester.pumpWidget(KuriPub(front: front));

    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    const lost = LinkError(fault: FaultCode.app, message: 'storage: no file');
    client.replies['versions'] = lost;
    await tap(find.text('mod.bg3  3'));
    await tap(find.text('Camera'));
    expect(find.textContaining('Camera could not be read'), findsOne);
    expect(find.textContaining('The home refused: no file.'), findsOne);

    client.replies['versions'] = golden('versions');
    client.replies['manifest'] = lost;
    await tap(find.text('Try again'));
    expect(find.textContaining('could not be read'), findsNothing);

    await tap(find.text('1.0'));
    expect(find.textContaining('Camera 1.0 could not be read'), findsOne);
    // A test that drives the page is told as well.
    await tester.runAsync(
      () => expectLater(
        front.showDetail('mod.bg3', 'Camera', '1.0'),
        throwsA(anything),
      ),
    );

    // Gone with the next thing that can be read.
    await tap(find.text('mod.bg3  3'));
    expect(find.textContaining('could not be read'), findsNothing);
  });

  group('a home whose depot does not answer', () {
    const nothing = LinkError(message: 'no route to the home');
    const refused = LinkError(fault: FaultCode.denied, message: 'no');
    // `{me: {dot: "ana"}, people: [], agents: []}`
    final people = Uint8List.fromList([
      ...[0xa3, 0x62, ...'me'.codeUnits, 0xa1, 0x63, ...'dot'.codeUnits],
      ...[0x63, ...'ana'.codeUnits, 0x66, ...'people'.codeUnits, 0x80],
      ...[0x66, ...'agents'.codeUnits, 0x80],
    ]);

    var closed = 0;
    setUp(() => closed = 0);

    /// With what the depot's kinds are asked of, and what chat says.
    Future<Front> open(
      WidgetTester tester,
      Future<LinkClient> Function() depot,
      Object chat,
    ) async {
      final f = Front();
      await tester.pumpWidget(KuriPub(front: f));
      await tester.runAsync(
        () => f
            .enter(
              Connection(
                Depot.on(HomeApp.reaching(depot)),
                (app) async => FakeClient({'chat.people': chat}),
                close: () async => closed++,
              ),
            )
            .catchError(f.failed),
      );
      await tester.pumpAndSettle();
      return f;
    }

    testWidgets('has its other services, and says so in its place', (
      tester,
    ) async {
      // The gateway says that it serves no depot before anything is asked.
      Object kinds = nothing;
      final f = await open(
        tester,
        () async =>
            kinds is LinkError ? throw kinds : FakeClient({'kinds': kinds}),
        people,
      );
      expect(closed, 0);
      expect(f.phase, Phase.ready);
      expect(f.who!.me.id, 'ana');
      expect(
        find.text(
          'The depot does not answer. The home does not answer. Is it on, and online?',
        ),
        findsOneWidget,
      );
      expect(find.text('The depot is empty.'), findsNothing);
      kinds = golden('kinds');
      await tester.runAsync(() async {
        await tester.tap(find.text('Try again'));
        await pumpEventQueue();
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('does not answer'), findsNothing);
      expect(find.text('mod.bg3  3'), findsOneWidget);
    });

    testWidgets('is there though all it says is no', (tester) async {
      final f = await open(
        tester,
        () async => FakeClient({'kinds': refused}),
        refused,
      );
      expect(f.phase, Phase.ready);
    });

    /// Opened by a link, or as [before] paired, at a home that refuses the
    /// depot and the chat so many times before it lets the page in; and how
    /// often each was asked.
    Future<({Front front, int depot, int chat, List<String> said})> opened(
      WidgetTester tester, {
      required int depot,
      required int chat,
      bool before = false,
    }) async {
      SharedPreferences.setMockInitialValues({
        if (before) ...{
          'kuri-pub.key': base64.encode(List.filled(32, 7)),
          'kuri-pub.home': jsonEncode({
            'id': 'aaaaaaaaaa1',
            'addrs': [],
            'relays': [],
          }),
        },
      });
      final kinds = _Refusing(depot, {'kinds': golden('kinds')});
      final talk = _Refusing(chat, {'chat.people': people});
      final said = <String>[];
      final f = Front(letIn: const Duration(milliseconds: 1))
        ..freshKey = (() => Uint8List(32))
        ..pairWith = ((key, ticket) async =>
            const PeerAddr(id: 'aaaaaaaaaa1', addrs: [], relays: []))
        ..connectWith = ((key, home) async =>
            Connection(Depot(kinds), (app) async => talk));
      f.addListener(() => said.add(f.status));
      await tester.pumpWidget(KuriPub(front: f));
      await tester.runAsync(() => f.open(before ? null : 'KURI-LINK:ANY'));
      await tester.pumpAndSettle();
      expect(f.phase, Phase.ready);
      expect(f.status, 'Connected');
      return (
        front: f,
        depot: kinds.times('kinds'),
        chat: talk.times('chat.people'),
        said: said,
      );
    }

    const letsIn = 'Paired. The home is about to let this page in…';

    testWidgets('is asked again by a page paired just now', (tester) async {
      final it = await opened(tester, depot: 3, chat: 3);
      expect((it.depot, it.chat), (4, 4));
      expect(it.said, contains(letsIn));
      expect(it.front.depotTrouble, isNull);
      expect(it.front.who!.me.id, 'ana');
      expect(find.text('mod.bg3  3'), findsOneWidget);
    });

    testWidgets('is asked but once by one that was paired before', (
      tester,
    ) async {
      final it = await opened(tester, depot: 99, chat: 99, before: true);
      expect((it.depot, it.chat), (1, 1));
      expect(it.said, isNot(contains(letsIn)));
    });

    testWidgets('is not asked for ever', (tester) async {
      final it = await opened(tester, depot: 99, chat: 99);
      expect((it.depot, it.chat), (6, 6));
      expect(it.front.depotTrouble, isA<LinkError>());
    });

    testWidgets('is asked once more, alone, where the chat let the page in', (
      tester,
    ) async {
      final it = await opened(tester, depot: 99, chat: 0);
      expect((it.depot, it.chat), (2, 1));
      expect(it.front.who!.me.id, 'ana');
    });

    testWidgets('lets the page in, and the chat a moment later', (
      tester,
    ) async {
      final it = await opened(tester, depot: 0, chat: 1);
      expect((it.depot, it.chat), (1, 2));
      expect(it.front.who!.me.id, 'ana');
    });

    testWidgets('and the chat let it in one after the other', (tester) async {
      final it = await opened(tester, depot: 3, chat: 2);
      expect((it.depot, it.chat), (4, 3));
      expect(it.front.depotTrouble, isNull);
    });

    testWidgets('is there though it has neither a depot nor chat', (
      tester,
    ) async {
      const none = LinkError(fault: FaultCode.notServed, message: 'x');
      final f = await open(tester, () async => throw none, none);
      expect(f.phase, Phase.ready);
      expect(f.who!.answered, isFalse);
      expect(closed, 0);
    });

    testWidgets('is not there where nothing answers', (tester) async {
      final f = await open(tester, () async => throw nothing, nothing);
      expect(f.phase, Phase.failed);
      expect(find.textContaining('no route to the home'), findsOneWidget);
      expect(closed, 1);
    });

    test('is reached by the page, as each service is asked', () {
      expect(Front().connectWith, Connection.toEach);
    });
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

  testWidgets('the page speaks the device\'s language, or English', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    Future<void> on(Locale locale) async {
      tester.platformDispatcher.localesTestValue = [locale];
      final front = Front();
      await tester.runAsync(
        () => front.openOn(Depot(FakeClient({'kinds': golden('kinds')}))),
      );
      await tester.pumpWidget(KuriPub(key: UniqueKey(), front: front));
      await tester.pumpAndSettle();
    }

    await on(const Locale('zh', 'CN'));
    for (final name in ['补丁', '仓库', '设置']) {
      expect(find.text(name), findsOneWidget);
    }
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('外观'), findsOneWidget);
    await on(const Locale('pt', 'PT'));
    expect(find.text('Depot'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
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

/// Refuses each method so many times before it answers it.
class _Refusing extends FakeClient {
  _Refusing(this.refusals, super.replies);

  final int refusals;

  /// How often it was asked [method].
  int times(String method) => asked.where((a) => a.method == method).length;

  @override
  Future<Uint8List> call({
    required String method,
    required List<int> argsCbor,
  }) async {
    final reply = await super.call(method: method, argsCbor: argsCbor);
    if (times(method) > refusals) return reply;
    throw const LinkError(fault: FaultCode.denied, message: 'no');
  }
}

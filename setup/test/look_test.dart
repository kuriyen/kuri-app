// Looking at a candidate: in a tab opened at the click, which goes away
// when there is nothing to show.

import 'dart:async';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/home_app.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:kuri_pub_setup/look.dart';

import 'fake_tab.dart';

void main() {
  final shown = Uri.parse(
    'https://preview.example/.kuri/open#0123456789abcdef',
  );

  /// A home with this previewer, and this setup service if it has one.
  Previewer at(FakeClient previewer, [FakeClient? setup]) => Previewer(
    (app) async => switch (app) {
      'pub-preview' => previewer,
      'pub-setup' when setup != null => setup,
      _ => throw const LinkError(
        fault: FaultCode.unavailable,
        message: 'no back end',
      ),
    },
  );

  test('the tab goes where the previewer says', () async {
    final client = FakeClient({'look': golden('look')});
    final tab = FakeTab();
    final link = await at(client).show('app', 'kuri-pub', '1.0+p2', tab: tab);
    expect(
      client.asked.single.args,
      cbor.decode(golden('ask_look')).toObject(),
    );
    expect(link, isNull);
    expect(tab.at, shown);
    expect(tab.closed, isFalse);
  });

  test('without a tab, the link is there to be pressed', () async {
    final link = await at(
      FakeClient({'look': golden('look')}),
    ).show('app', 'kuri-pub', '1.0+p2', tab: null);
    expect(link!.url, shown);
    expect(link.lasts, const Duration(seconds: 60));
  });

  test('a tab with nothing to show goes away', () async {
    final tab = FakeTab();
    final client = FakeClient({
      'look': const LinkError(fault: FaultCode.app, message: 'not_found: gone'),
    });
    await expectLater(
      at(client).show('app', 'kuri-pub', '1.0+p2', tab: tab),
      throwsA(isA<DepotFault>()),
    );
    expect(tab.closed, isTrue);
    expect(tab.at, isNull);
  });

  test('an address that is no web page is not opened', () async {
    for (final url in ['javascript:alert(1)', 'data:text/html,x', '/here']) {
      final tab = FakeTab();
      final reply = cbor.encode(CborValue({'url': url, 'secs': 60}));
      await expectLater(
        at(
          FakeClient({'look': Uint8List.fromList(reply)}),
        ).show('app', 'kuri-pub', '1.0', tab: tab),
        throwsFormatException,
        reason: url,
      );
      expect(tab.at, isNull);
      expect(tab.closed, isTrue);
    }
  });

  group('the ticket the tab pairs with', () {
    Future<Uri> opened(FakeClient setup) async {
      final tab = FakeTab();
      final previewer = FakeClient({'look': golden('look')});
      await at(previewer, setup).show('app', 'kuri-pub', '1.0+p2', tab: tab);
      return tab.at!;
    }

    test('is on the link, after the secret', () async {
      final setup = FakeClient({'look_ticket': ticketFor('preview.example')});
      expect(await opened(setup), Uri.parse('$shown.kuri1abc'));
      expect(setup.asked.single.args, isEmpty);
    });

    test('is asked for anew each time', () async {
      final setup = FakeClient({'look_ticket': ticketFor('preview.example')});
      final looks = at(FakeClient({'look': golden('look')}), setup);
      for (var k = 0; k < 2; k++) {
        await looks.show('app', 'kuri-pub', '1.0+p2', tab: FakeTab());
      }
      expect(setup.asked, hasLength(2));
    });

    test('goes to no other place than its own', () async {
      for (final host in ['elsewhere.example', 'preview.example:8443']) {
        final setup = FakeClient({'look_ticket': ticketFor(host)});
        expect(await opened(setup), shown, reason: host);
      }
    });

    test('cannot end the fragment or add to it', () async {
      final setup = FakeClient({
        'look_ticket': ticketFor('preview.example', ticket: 'a#b.c d'),
      });
      final at = await opened(setup);
      expect(at.toString(), '$shown.a%23b.c%20d');
    });

    test('is not waited for where the home gives none', () async {
      for (final refusal in [
        const LinkError(fault: FaultCode.app, message: 'not_found: no page'),
        const LinkError(message: 'the stream broke'),
      ]) {
        expect(await opened(FakeClient({'look_ticket': refusal})), shown);
      }
      final odd = Uint8List.fromList(cbor.encode(CborValue({'ticket': 1})));
      expect(await opened(FakeClient({'look_ticket': odd})), shown);
    });

    testWidgets('is waited for only so long', (tester) async {
      final tab = FakeTab();
      final previewer = FakeClient({'look': golden('look')});
      final shows = Previewer(
        (app) => app == 'pub-preview'
            ? Future.value(previewer)
            : Completer<LinkClient>().future,
      ).show('app', 'kuri-pub', '1.0+p2', tab: tab);
      await tester.pump(Previewer.ticketPatience - const Duration(seconds: 1));
      expect(tab.at, isNull);
      await tester.pump(const Duration(seconds: 1));
      await shows;
      expect(tab.at, shown);
    });
  });
}

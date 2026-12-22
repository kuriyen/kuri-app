// Looking at a candidate: in a tab opened at the click, which goes away
// when there is nothing to show.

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

  test('the tab goes where the previewer says', () async {
    final client = FakeClient({'look': golden('look')});
    final tab = FakeTab();
    final link = await Previewer(
      client,
    ).show('app', 'kuri-pub', '1.0+p2', tab: tab);
    expect(
      client.asked.single.args,
      cbor.decode(golden('ask_look')).toObject(),
    );
    expect(link, isNull);
    expect(tab.at, shown);
    expect(tab.closed, isFalse);
  });

  test('without a tab, the link is there to be pressed', () async {
    final link = await Previewer(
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
      Previewer(client).show('app', 'kuri-pub', '1.0+p2', tab: tab),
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
        Previewer(
          FakeClient({'look': Uint8List.fromList(reply)}),
        ).show('app', 'kuri-pub', '1.0', tab: tab),
        throwsFormatException,
        reason: url,
      );
      expect(tab.at, isNull);
      expect(tab.closed, isTrue);
    }
  });
}

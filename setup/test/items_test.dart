// Items cut out of a stream, whatever pieces it comes in, and the bounds
// that keep a broken or hostile one from filling the page's memory.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_pub_setup/items.dart';

void main() {
  test('items come whole, however the stream is cut on the way', () {
    final bytes = golden('follow');
    for (final cut in [1, 2, 7, 64, bytes.length]) {
      final reader = ItemReader();
      final items = <Map<String, Object?>>[];
      for (var at = 0; at < bytes.length; at += cut) {
        final end = at + cut < bytes.length ? at + cut : bytes.length;
        items.addAll(reader.add(bytes.sublist(at, end)));
      }
      expect(reader.midItem, isFalse);
      expect(items.map((i) => i.keys.single), [
        'welcome',
        'event',
        'event',
        'event',
        'still',
        'newer',
        'event',
        'event',
      ], reason: 'cut every $cut bytes');
      expect(items.first, {
        'welcome': {'log': '18a3f0c2d9e4', 'last': 3, 'missed': 0},
      });
      final question = items[3]['event'] as Map<String, Object?>;
      expect(question['n'], 3);
      expect(question['at'], isA<int>());
      expect(question['cut'], isTrue);
    }
  });

  test('what stops within an item is known to have', () {
    final bytes = golden('follow');
    final reader = ItemReader()..add(bytes.sublist(0, bytes.length - 3));
    expect(reader.midItem, isTrue);
  });

  test('an item over 64 KiB is refused, before all of it came', () {
    // A header that announces a text over the bound.
    expect(
      () => ItemReader().add([0x7a, 0x00, 0x01, 0x00, 0x00]),
      throwsFormatException,
    );
    // {"x": a text}: whole at the bound, and one byte over it.
    List<int> map(int text) => [
      ...[0xa1, 0x61, 0x78, 0x7a, 0x00, 0x00, text >> 8, text & 255],
      ...Uint8List(text),
    ];
    expect(ItemReader().add(map(maxItem - 8)), hasLength(1));
    expect(() => ItemReader().add(map(maxItem - 7)), throwsFormatException);
    // An array whose header fits, of small elements, not whole by then.
    final reader = ItemReader();
    expect(reader.add([0x99, 0x75, 0x30]), isEmpty); // 30000 elements
    expect(
      () => reader.add([
        for (var k = 0; k < 25000; k++) ...[0x19, 1, 2],
      ]),
      throwsFormatException,
    );
    // A map of 40000 entries takes 80000 bytes at the least.
    expect(() => ItemReader().add([0xb9, 0x9c, 0x40]), throwsFormatException);
  });

  test('what is not the contract\'s is refused', () {
    // An indefinite length, a text for an item, and nesting without end.
    expect(() => ItemReader().add([0xbf, 0xff]), throwsFormatException);
    expect(() => ItemReader().add([0x61, 0x78]), throwsFormatException);
    expect(
      () => ItemReader().add(List.filled(40, 0x81)),
      throwsFormatException,
    );
  });
}

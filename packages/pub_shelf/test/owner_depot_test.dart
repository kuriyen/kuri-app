// Bringing a blob into the depot: what is stored, and that no stream is left
// open.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/testing.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:pub_shelf/owner_depot.dart';

void main() {
  group('a put closes its stream however it ends', () {
    final blob = Uint8List.fromList(List.generate(300 << 10, (i) => i * 3));
    final digest = Digest('sha256', MemoryDepot.hexOf(blob));
    late MemoryDepot memory;

    setUp(() => memory = MemoryDepot());

    test('stored', () async {
      expect(await OwnerDepot(memory).put(digest, blob), isTrue);
      expect(memory.blobs[digest.hex], blob);
      expect(memory.openPuts, isEmpty);
    });

    test('refused by the depot', () async {
      final wrong = Digest('sha256', MemoryDepot.hexOf([1]));
      await expectLater(
        OwnerDepot(memory).put(wrong, blob),
        throwsA(
          isA<DepotFault>().having((f) => f.code, 'code', 'digest_mismatch'),
        ),
      );
      expect(memory.openPuts, isEmpty);
    });

    test('broken on the way', () async {
      memory.putBreaks = true;
      await expectLater(
        OwnerDepot(memory).put(digest, blob),
        throwsA(isA<LinkError>()),
      );
      expect(memory.blobs, isEmpty);
      expect(memory.openPuts, isEmpty);
    });

    test('refused before it opens: no stream', () async {
      memory.denied = {'put'};
      await expectLater(
        OwnerDepot(memory).put(digest, blob),
        throwsA(isA<LinkError>()),
      );
      expect(memory.asked, ['put']);
      expect(memory.openPuts, isEmpty);
    });
  });
}

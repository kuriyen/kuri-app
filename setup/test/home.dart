// A home with one app: a version in use, one before it, and changes that
// wait. What the depot answers is package:kuri_home/testing.dart's.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:kuri_home/testing.dart';

class Home {
  final depot = MemoryDepot();

  /// Digests by `name@version`, to name a base.
  final Map<String, Map<String, String>> _digests = {};

  void _add(
    String name,
    String version, {
    String kind = 'app',
    Map<String, Object?>? origin,
    String? channel,
    String? heldFor,
    Map<String, Object?>? told,
  }) {
    depot.add(
      {'kind': kind, 'name': name, 'version': version, 'origin': ?origin},
      channel: channel,
      heldFor: heldFor,
      told: told,
    );
    _digests['$name@$version'] = MemoryDepot.digestOf(
      depot.versions[kind]![name]!.last,
    );
  }

  void version(
    String version, {
    String name = 'kuri-pub',
    String kind = 'app',
    bool inUse = false,
  }) => _add(name, version, kind: kind, channel: inUse ? 'stable' : null);

  /// A change that began with `base` and was made for ana, who had said
  /// `told`.
  void change(
    String version, {
    required String base,
    required List<String> asked,
    String name = 'kuri-pub',
    String? person = 'ana',
    String? told,
    bool toldIsCut = false,
  }) {
    final record = Uint8List.fromList(
      cbor.encode(
        CborValue({
          'format': 1,
          'intent': asked,
          'agent': 'tinker',
          'base': _digests['$name@$base'],
          'created': 1796860800000,
        }),
      ),
    );
    final hex = MemoryDepot.hexOf(record);
    depot.blobs[hex] = record;
    _add(
      name,
      version,
      origin: {
        'type': 'patch',
        'base': _digests['$name@$base'],
        'patch': {'alg': 'sha256', 'hex': hex},
        'source': {'alg': 'sha256', 'hex': hex},
      },
      heldFor: person,
      told: told == null
          ? null
          : {'text': told, 'at': 1796860800000, if (toldIsCut) 'cut': true},
    );
  }

  String? get inUse => depot.channels['app']?['kuri-pub']?['stable']?.$1;
}

/// 1.0, then 2.0 in use, and a change to 2.0 that waits.
Home home() => Home()
  ..version('1.0')
  ..version('2.0', inUse: true)
  ..change('2.0+p1', base: '2.0', asked: ['Make the buttons bigger']);

// A CBOR sequence (RFC 8742) cut apart as its bytes arrive, as
// `kuri_pub::items` does it.

import 'dart:typed_data';

import 'package:cbor/cbor.dart';

/// The most one item takes (`kuri_pub::items::MAX_ITEM`).
const maxItem = 64 << 10;

/// Splits bytes as they arrive into items, each a map of at most [maxItem]
/// bytes.
/// It finds where an item ends from the CBOR headers, so the bound holds
/// exactly, and [midItem] says whether bytes of an unfinished one are left.
/// Indefinite lengths are refused: the contract's CBOR has none.
class ItemReader {
  var _held = Uint8List(0);

  /// Takes `bytes`; returns the items they complete, in order.
  List<Map<String, Object?>> add(List<int> bytes) {
    _held = Uint8List.fromList([..._held, ...bytes]);
    final items = <Map<String, Object?>>[];
    while (true) {
      final end = _end(_held, 0, 0);
      if (end == null) {
        if (_held.length > maxItem) throw _tooLong;
        return items;
      }
      if (end > maxItem) throw _tooLong;
      final item = _plain(cbor.decode(_held.sublist(0, end)).toObject());
      if (item is! Map<String, Object?>) {
        throw const FormatException('an item that is not a map');
      }
      items.add(item);
      _held = _held.sublist(end);
    }
  }

  /// Whether some of an item came, and not all of it.
  bool get midItem => _held.isNotEmpty;
}

/// `value` with its maps' keys as the text they are, and its numbers as
/// `int`: in a browser the decoder gives a time in milliseconds as a
/// [BigInt].
Object? _plain(Object? value) => switch (value) {
  final Map map => {
    for (final MapEntry(:key, :value) in map.entries) '$key': _plain(value),
  },
  final List list => [for (final each in list) _plain(each)],
  final BigInt n when n.isValidInt => n.toInt(),
  _ => value,
};

const _tooLong = FormatException('an item over 64 KiB');

/// Where the item at `at` in `b` ends, or `null` if `b` stops before it
/// does.
int? _end(Uint8List b, int at, int depth) {
  if (depth > 16) throw const FormatException('items nested too deep');
  if (at >= b.length) return null;
  final major = b[at] >> 5, info = b[at] & 31;
  at++;
  int arg;
  if (info < 24) {
    arg = info;
  } else if (info < 28) {
    final n = 1 << (info - 24);
    if (at + n > b.length) return null;
    arg = 0;
    for (var k = 0; k < n; k++) {
      // Past [maxItem] the value no longer matters: it is refused below.
      arg = arg > maxItem ? arg : arg * 256 + b[at + k];
    }
    at += n;
  } else {
    throw const FormatException('an indefinite or reserved length');
  }
  switch (major) {
    // `b` starts where the item does, so `at + arg` is at least how long
    // it is: a string ends there, and each element takes a byte or more.
    case 2 || 3:
      if (at + arg > maxItem) throw _tooLong;
      return at + arg <= b.length ? at + arg : null;
    case 4 || 5:
      // A map's entry is two elements.
      final elements = major == 5 ? 2 * arg : arg;
      if (at + elements > maxItem) throw _tooLong;
      for (var k = 0; k < elements; k++) {
        final next = _end(b, at, depth + 1);
        if (next == null) return null;
        at = next;
      }
      return at;
    case 6:
      return _end(b, at, depth + 1);
    default:
      return at;
  }
}

import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:kuri_pub_setup/platform/export.dart';

/// A tab that notes where it was sent.
class FakeTab implements EmptyTab {
  Uri? at;
  bool closed = false;

  @override
  void go(Uri url) => at = url;

  @override
  void close() => closed = true;
}

/// What the setup service answers `look_ticket` with: a ticket for the
/// preview page at `host`.
Uint8List ticketFor(String host, {String ticket = 'kuri1abc'}) =>
    Uint8List.fromList(
      cbor.encode(
        CborValue({
          'number': 7,
          'done': false,
          'ticket': ticket,
          'link': 'https://$host/#$ticket',
          'name': 't-1',
          'expires': 1796860800000,
        }),
      ),
    );

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_home/home_app.dart';
import 'package:kuri_home/words.dart';
import 'package:kuri_link/kuri_link.dart';

void main() {
  const away = 'The home does not answer. Is it on, and online?';
  for (final (e, said) in <(Object, String)>[
    (const LinkError(message: 'no route'), away),
    (TimeoutException('x'), away),
    (
      const LinkError(fault: FaultCode.unavailable, message: 'x'),
      'This part of the home does not run now.',
    ),
    // A home that answers and has no such service.
    (
      const LinkError(fault: FaultCode.notServed, message: 'x'),
      'This part of the home does not run now.',
    ),
    (
      const LinkError(streamCode: 1, message: 'x'),
      'This part of the home broke off on the way. Trying again may help.',
    ),
    (
      const LinkError(fault: FaultCode.denied, message: 'x'),
      'The home does not allow this page to do that.',
    ),
    (const DepotFault('not_found', ''), 'It is not there any more.'),
    (
      const DepotFault('not_found', 'Camera 2.0'),
      'It is not there any more: Camera 2.0.',
    ),
    (
      const DepotFault('storage', 'no space left.'),
      'The home refused: no space left.',
    ),
    (const DepotFault('storage', ''), 'The home refused: storage.'),
    (
      const LinkError(fault: FaultCode.unknown, message: 'out of memory'),
      'The home could not: out of memory.',
    ),
    (
      const LinkError(fault: FaultCode.unknown, message: ''),
      'The home could not, and did not say why.',
    ),
  ]) {
    test('$e: "$said"', () => expect(inWords(e), said));
  }

  test('one nobody thought of is not shown as it is', () {
    expect(inWords(StateError('x')), 'Something went wrong in this page.');
  });

  test('an answer that cannot be read may come from a newer home', () {
    expect(inWords(const FormatException('x')), contains('may be newer'));
  });
}

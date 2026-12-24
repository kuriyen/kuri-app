// What went wrong with the home, in words for the person and not the wire's.

import 'dart:async' show TimeoutException;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError;

import 'backend.dart' show homeAnswered;
import 'home_app.dart' show DepotFault;

/// Whether nothing answered: the way to the home is broken, and may be
/// there again in a moment.
bool isAway(Object e) =>
    e is TimeoutException || e is LinkError && !homeAnswered(e);

/// What to tell the person of [e], as sentences that can follow what could not
/// be done. A refusal's own words are kept: the contract has them for people.
String inWords(Object e) => switch (e) {
  _ when isAway(e) => 'The home does not answer. Is it on, and online?',
  // It does not run, or the home has none.
  LinkError(fault: FaultCode.unavailable || FaultCode.notServed) =>
    'This part of the home does not run now.',
  LinkError(fault: FaultCode.denied) =>
    'The home does not allow this page to do that.',
  LinkError(
    fault: FaultCode.methodNotFound ||
        FaultCode.badRequest ||
        FaultCode.unsupportedVersion,
  ) ||
  FormatException() =>
    'The home and this page do not understand each other. One may be newer: '
        'loading the page again may help.',
  DepotFault(code: 'not_found', detail: '') => 'It is not there any more.',
  DepotFault(code: 'not_found', :final detail) =>
    'It is not there any more: ${_ended(detail)}',
  DepotFault(:final code, detail: '') => 'The home refused: $code.',
  DepotFault(:final detail) => 'The home refused: ${_ended(detail)}',
  LinkError(streamCode: _?) =>
    'This part of the home broke off on the way. Trying again may help.',
  LinkError(message: '') => 'The home could not, and did not say why.',
  LinkError(:final message) => 'The home could not: ${_ended(message)}',
  _ => _strange(e),
};

/// One that nobody here thought of says nothing to a person: it goes to the
/// browser's console as it is.
String _strange(Object e) {
  debugPrint('$e');
  return 'Something went wrong in this page.';
}

String _ended(String said) => said.endsWith('.') ? said : '$said.';

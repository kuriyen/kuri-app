// What went wrong, in words for the person and not the wire's.

import 'dart:async' show TimeoutException;

import 'package:kuri_home/backend.dart' show homeAnswered;
import 'package:kuri_home/home_app.dart' show DepotFault;
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError;

/// Whether `e` says that this person may not: the home's gateway refuses
/// what a pairing does not include, and an application asks again itself.
bool isRefusal(Object e) => switch (e) {
  DepotFault(code: 'read_only' || 'no_person') => true,
  LinkError(fault: FaultCode.denied) => true,
  _ => false,
};

/// Whether nothing answered: the way to the home is broken, and may be
/// there again in a moment.
bool isAway(Object e) =>
    e is TimeoutException ||
    e is LinkError && e.fault == null && !homeAnswered(e);

const ownersOnly = 'Only an owner of this home can do this.';

/// What to tell the person of `e`.
String inWords(Object e) => switch (e) {
  _ when isRefusal(e) => ownersOnly,
  _ when isAway(e) => 'The home does not answer. Is it on, and online?',
  // It does not run, or the home has none.
  LinkError(fault: FaultCode.unavailable || null) =>
    'This part of the home does not run now.',
  DepotFault(code: 'not_found') => 'It is not there any more.',
  DepotFault(:final code, :final detail) => detail.isEmpty ? code : detail,
  LinkError(:final message) => message,
  _ => '$e',
};

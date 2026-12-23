// What went wrong, in words for the person and not the wire's.

import 'package:kuri_home/home_app.dart' show DepotFault;
import 'package:kuri_home/words.dart' as home;
import 'package:kuri_link/kuri_link.dart' show FaultCode, LinkError;

export 'package:kuri_home/words.dart' show isAway;

/// Whether `e` says that this person may not: the home's gateway refuses
/// what a pairing does not include, and an application asks again itself.
bool isRefusal(Object e) => switch (e) {
  DepotFault(code: 'read_only' || 'no_person') => true,
  LinkError(fault: FaultCode.denied) => true,
  _ => false,
};

const ownersOnly = 'Only an owner of this home can do this.';

/// What to tell the person of `e`.
String inWords(Object e) => isRefusal(e) ? ownersOnly : home.inWords(e);

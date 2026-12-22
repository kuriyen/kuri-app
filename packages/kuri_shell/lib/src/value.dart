import 'dart:typed_data';

import 'backend.dart';

/// The largest integer a value may carry: past it, Dart on the web loses
/// digits.
const maxSafeInteger = 9007199254740991;

/// Throws [BackendError] `bad_answer` unless [value] keeps the rules of
/// [Backend]: JSON-shaped, no bytes, integers within 2^53.
void checkValue(Object? value) {
  switch (value) {
    case double(:final isFinite) when !isFinite:
      throw BackendError('bad_answer', message: 'not a JSON number: $value');
    case null || bool() || String() || double():
      return;
    case int(:final abs) when abs() > maxSafeInteger:
      throw BackendError('bad_answer', message: 'integer past 2^53: $value');
    case int():
      return;
    // Bytes go by upload and download, never in a value.
    case TypedData():
      throw const BackendError('bad_answer', message: 'bytes in a value');
    case List():
      value.forEach(checkValue);
    case Map():
      for (final MapEntry(:key, value: v) in value.entries) {
        if (key is! String) {
          throw BackendError('bad_answer', message: 'map key $key');
        }
        checkValue(v);
      }
    default:
      throw BackendError('bad_answer', message: '${value.runtimeType}');
  }
}

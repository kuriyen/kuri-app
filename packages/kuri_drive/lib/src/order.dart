// The order a folder is shown in.

import 'api.dart';

enum SortBy { name, modified, size }

/// As a person counts: `2.jpg` before `10.jpg`, large and small letters
/// alike.
int compareNames(String a, String b) {
  final (x, y) = (a.toLowerCase(), b.toLowerCase());
  var i = 0, j = 0;
  while (i < x.length && j < y.length) {
    final (p, q) = (_digits(x, i), _digits(y, j));
    if (p > i && q > j) {
      final c = _number(x.substring(i, p), y.substring(j, q));
      if (c != 0) return c;
      (i, j) = (p, q);
    } else {
      final c = x.codeUnitAt(i).compareTo(y.codeUnitAt(j));
      if (c != 0) return c;
      i++;
      j++;
    }
  }
  final rest = (x.length - i).compareTo(y.length - j);
  return rest != 0 ? rest : a.compareTo(b);
}

int _digits(String s, int from) {
  var at = from;
  while (at < s.length && s.codeUnitAt(at) ^ 0x30 <= 9) {
    at++;
  }
  return at;
}

/// Of any length, so not as an int.
int _number(String a, String b) {
  final (x, y) = (_significant(a), _significant(b));
  final longer = x.length.compareTo(y.length);
  return longer != 0 ? longer : x.compareTo(y);
}

String _significant(String digits) => digits.replaceFirst(RegExp('^0+'), '');

/// Folders first, then by [by]; what is alike in that goes by name.
List<Item> ordered(
  Iterable<Item> entries, {
  SortBy by = SortBy.name,
  bool down = false,
}) {
  int compare(Item a, Item b) {
    if (a.dir != b.dir) return a.dir ? -1 : 1;
    final c = switch (by) {
      SortBy.name => 0,
      SortBy.modified => a.modified.compareTo(b.modified),
      SortBy.size => a.size.compareTo(b.size),
    };
    if (c != 0) return down ? -c : c;
    final n = compareNames(a.name, b.name);
    return down && by == SortBy.name ? -n : n;
  }

  return entries.toList()..sort(compare);
}

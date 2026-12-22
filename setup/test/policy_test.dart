// What the page's own policy (web/index.html) lets the engine do. A browser
// says nothing to the person when a policy keeps something from the page: the
// part that needed it is just missing.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the policy lets in the styles the engine writes', () {
    final page = File('web/index.html').readAsStringSync();
    final styles = RegExp(r"style-src ([^;]*);").firstMatch(page)!.group(1)!;
    // Text that can be selected adds an empty style, and fills it by script
    // (Flutter 3.47): what is checked is the hash of nothing.
    expect(
      styles,
      contains("'sha256-47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU='"),
    );
    expect(styles, isNot(contains('unsafe')));
  });
}

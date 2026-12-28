import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_shell/kuri_shell.dart';

void main() {
  TextEditingValue at(String text, {int? caret, TextRange? composing}) =>
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: caret ?? text.length),
        composing: composing ?? TextRange.empty,
      );
  final four = AtMost(4);

  test('counts as the service does', () {
    // One to the eye, and five to the service.
    const family = '👨‍👩‍👧';
    expect(family.runes, hasLength(5));
    expect(four.formatEditUpdate(at('ab'), at('ab$family')).text, 'ab');
    expect(
      AtMost(7).formatEditUpdate(at('ab'), at('ab$family')).text,
      'ab$family',
    );
    expect(four.formatEditUpdate(at(''), at('一二三四')).text, '一二三四');
  });

  test('what is too long loses its end, and the caret is in what is left', () {
    final now = four.formatEditUpdate(at('a'), at('abcdef'));
    expect((now.text, now.selection.extentOffset), ('abcd', 4));
  });

  test('typed into a full one, nothing is pushed out', () {
    final full = at('abcd', caret: 1);
    expect(four.formatEditUpdate(full, at('aXbcd', caret: 2)), full);
  });

  test('what is being composed is left until it is done', () {
    final composing = at(
      'abczhong',
      composing: const TextRange(start: 3, end: 8),
    );
    expect(four.formatEditUpdate(at('abc'), composing), composing);
    expect(four.formatEditUpdate(composing, at('abc中文')).text, 'abc中');
  });
}

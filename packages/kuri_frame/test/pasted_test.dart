import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_frame/src/pasted.dart';

void main() {
  bool means(String text, Set<String> names) => meansFiles(
    text,
    names,
    normal: (text) => text.replaceAll('e\u0301', '\u00e9'),
  );

  test('a picture alone is what is meant', () {
    expect(means('', {'image.png'}), isTrue);
  });

  test('beside a text it is the picture of that text', () {
    for (final text in ['1\t2\r\n', 'image', '\r\n', '\t\r\n', '  ', '\n']) {
      expect(means(text, {'image.png'}), isFalse, reason: '"$text"');
    }
  });

  test('the names of the files beside them are no text', () {
    expect(means('a.txt', {'a.txt'}), isTrue);
    expect(means('/Users/me/a.txt', {'a.txt'}), isTrue);
    expect(means('a.txt\rb.txt', {'a.txt', 'b.txt'}), isTrue);
    expect(means('a.txt\nb.txt\n', {'a.txt', 'b.txt'}), isTrue);
    expect(means('a.txt\nand more', {'a.txt'}), isFalse);
    expect(means('cafe\u0301.txt', {'caf\u00e9.txt'}), isTrue);
    expect(means(' a.txt ', {' a.txt '}), isTrue);
  });
}

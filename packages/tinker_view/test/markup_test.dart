import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinker_view/src/markup.dart';

const _strong = TextStyle(fontWeight: FontWeight.bold);
const _code = TextStyle(fontFamily: 'code');

void main() {
  /// Strong words in `<>`, code in `{}`.
  String read(String markdown) {
    final out = StringBuffer();
    final all = markup(markdown, strong: _strong, code: _code);
    for (final span in all.children!.cast<TextSpan>()) {
      out.write(switch (span.style) {
        _strong => '<${span.text}>',
        _code => '{${span.text}}',
        _ => span.text,
      });
    }
    return '$out';
  }

  test('markup goes and words stay', () {
    expect(
      read(
        '## Done\n\nThe **Windows** job `a**b`.\n\n\n```sh\n  rm # **x**\n'
        '```\n\n- one\n  * two\n\n| a | b |\n|---|:-:|\n| 1 | 2 |\n',
      ),
      '<Done>\n\nThe <Windows> job {a**b}.\n\n{  rm # **x**}\n\n'
      '• one\n  • two\n\n| a | b |\n| 1 | 2 |',
    );
    expect(read('#nottag __init__ a*b 2 ** 3'), '#nottag __init__ a*b 2 < 3>');
    expect(read(''), '');
  });

  test('a long line of brackets takes no long time', () {
    final time = Stopwatch()..start();
    for (final part in ['[', '[a](', '[](x', '**[`']) {
      read(part * 8000);
    }
    expect(time.elapsedMilliseconds, lessThan(1000));
  });

  test('a link shows where it goes', () {
    expect(
      read('see [Nexus](https://evil.example) x'),
      'see Nexus (https://evil.example) x',
    );
    expect(read('[a](a) [b [c](d'), 'a [b [c](d');
    expect(read('`[a](b)`'), '{[a](b)}');
  });
}

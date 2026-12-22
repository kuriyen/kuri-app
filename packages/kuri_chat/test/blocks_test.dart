// What a person types, as the blocks it is sent as, and back.

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_chat/src/blocks.dart';

const bo = (name: 'Bo', dot: 'bo');
const boris = (name: 'Bo Ris', dot: 'boris');
const all = (name: 'everyone', dot: null);

String name(String? dot) => switch (dot) {
  null => 'everyone',
  'bo' => 'Bo',
  'boris' => 'Bo Ris',
  _ => 'Someone',
};

void main() {
  test('words are words, their ends cut', () {
    expect(blocksOf('  hello\nthere \n'), [const Words('hello\nthere')]);
    expect(blocksOf(' \n '), isEmpty);
    expect(blocksOf('a *b* [c](d) @Bo'), [
      const Words('a *b* [c](d) @Bo'),
    ], reason: 'only who was picked is called');
  });

  test('those picked are called, the longest name first, each once', () {
    expect(blocksOf('@Bo Ris and @Bo, @Bo!', [bo, boris]), const [
      Call('boris'),
      Words(' and '),
      Call('bo'),
      Words(', @Bo!'),
    ]);
    expect(blocksOf('hi @everyone', [all]), const [Words('hi '), CallAll()]);
    expect(blocksOf('no longer here', [bo]), const [Words('no longer here')]);
  });

  test('an address is a link, without what the sentence puts after it', () {
    for (final (typed, url, after) in [
      ('https://a.example/x?y=1#z', 'https://a.example/x?y=1#z', ''),
      ('https://a.example.', 'https://a.example', '.'),
      ('https://a.example/看。', 'https://a.example/看', '。'),
      ('(https://a.example/b)', 'https://a.example/b', ')'),
      ('https://a.example/b_(c)', 'https://a.example/b_(c)', ''),
    ]) {
      expect(blocksOf(typed).whereType<Link>().single.url, url);
      expect(
        blocksOf(typed).last,
        after.isEmpty ? Link(url) : Words(after),
        reason: typed,
      );
    }
    for (final plain in ['https://', 'a.example', 'javascript:alert(1)']) {
      expect(blocksOf(plain), [Words(plain)]);
    }
  });

  test('code stands between fences on lines of their own', () {
    expect(
      blocksOf('see:\n```dart\nmain() {}\n\n@Bo https://a.example\n```\nok', [
        bo,
      ]),
      const [
        Words('see:'),
        Code('main() {}\n\n@Bo https://a.example', language: 'dart'),
        Words('ok'),
      ],
    );
    expect(blocksOf('```\nls\n```'), const [Code('ls')]);
    expect(blocksOf('```\nls'), const [Words('```\nls')]);
    expect(blocksOf('a ``` b'), const [Words('a ``` b')]);
  });

  test('what was sent is typed again as it was', () {
    for (final (text, called) in [
      ('hello\nthere', <Called>[]),
      ('@Bo Ris and @Bo', [boris, bo]),
      ('hi @everyone: https://a.example.', [all]),
      ('see:\n```dart\nmain() {}\n```\nok', <Called>[]),
      ('```\na\n```\n```\nb\n```', <Called>[]),
    ]) {
      final blocks = blocksOf(text, called);
      expect(typed(blocks, name), isNotNull, reason: text);
      expect(typed(blocks, name)!.text, text);
      expect(
        blocksOf(typed(blocks, name)!.text, typed(blocks, name)!.called),
        blocks,
      );
    }
  });

  test('what cannot be typed is not offered to be changed', () {
    expect(
      typed(const [Link('https://a.example', text: 'here')], name),
      isNull,
    );
    expect(typed(const [Words('a'), Unknown()], name), isNull);
    expect(typed(const [Words('https://a.example')], name), isNull);
  });

  test('a block of a later version is read as one it cannot show', () {
    expect(Block.read({'type': 'video', 'url': 'x'}), const Unknown());
    expect(Block.read({'type': 'text'}), const Unknown());
    expect(Block.read('text'), const Unknown());
  });

  test('blocks are written as the contract has them', () {
    expect(
      [
        for (final b in const [
          Words('hi'),
          Code('ls'),
          Code('x', language: 'sh'),
          Call('bo'),
          CallAll(),
          Link('https://a.example'),
        ])
          b.written,
      ],
      [
        {'type': 'text', 'text': 'hi'},
        {'type': 'code', 'text': 'ls'},
        {'type': 'code', 'language': 'sh', 'text': 'x'},
        {'type': 'mention', 'dot': 'bo'},
        {'type': 'mention_all'},
        {'type': 'link', 'url': 'https://a.example'},
      ],
    );
  });

  test('one line, for a list', () {
    expect(
      inOneLine(const [Words('see\n\n '), Call('bo'), Code('a\nb')], name),
      'see @Bo a b',
    );
  });
}

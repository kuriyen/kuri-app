// What a message says: a list of blocks, not a text with marks in it. What a
// person types becomes blocks here, before it is sent; nothing in a text that
// came is taken for a link or a call.

import 'package:flutter/foundation.dart' show listEquals;

sealed class Block {
  const Block();

  /// One this version does not know is kept as [Unknown], to say that there
  /// is something it cannot show.
  factory Block.read(Object? said) => switch (said) {
    {'type': 'text', 'text': final String text} => Words(text),
    {'type': 'code', 'text': final String text} => Code(
      text,
      language: switch (said['language']) {
        final String language => language,
        _ => null,
      },
    ),
    {'type': 'mention', 'dot': final String dot} => Call(dot),
    {'type': 'mention_all'} => const CallAll(),
    {'type': 'link', 'url': final String url} => Link(
      url,
      text: switch (said['text']) {
        final String text => text,
        _ => null,
      },
    ),
    _ => const Unknown(),
  };

  Map<String, Object?> get written;

  @override
  bool operator ==(Object other) =>
      other is Block && _same(written, other.written);

  @override
  int get hashCode => Object.hashAll(written.values);

  static bool _same(Map<String, Object?> a, Map<String, Object?> b) =>
      listEquals([...a.keys], [...b.keys]) &&
      listEquals([...a.values], [...b.values]);
}

/// Plain text.
final class Words extends Block {
  const Words(this.text);
  final String text;

  @override
  Map<String, Object?> get written => {'type': 'text', 'text': text};
}

/// Shown as it is, in fixed width.
final class Code extends Block {
  const Code(this.text, {this.language});
  final String text;
  final String? language;

  @override
  Map<String, Object?> get written => {
    'type': 'code',
    'language': ?language,
    'text': text,
  };
}

/// Calls one dot.
final class Call extends Block {
  const Call(this.dot);
  final String dot;

  @override
  Map<String, Object?> get written => {'type': 'mention', 'dot': dot};
}

final class CallAll extends Block {
  const CallAll();

  @override
  Map<String, Object?> get written => {'type': 'mention_all'};
}

final class Link extends Block {
  const Link(this.url, {this.text});
  final String url;
  final String? text;

  @override
  Map<String, Object?> get written => {
    'type': 'link',
    'url': url,
    'text': ?text,
  };
}

final class Unknown extends Block {
  const Unknown();

  @override
  Map<String, Object?> get written => throw StateError('nothing to write');

  @override
  bool operator ==(Object other) => other is Unknown;

  @override
  int get hashCode => 0;
}

/// Someone called in what is being written: the text says `@` and [name], and
/// [dot] is who that is; null for everyone. Only one picked from a list is
/// called: the same letters typed are letters.
typedef Called = ({String name, String? dot});

/// Three backticks on a line of their own, and a language perhaps, open and
/// close code.
final _fence = RegExp(
  r'^```([^\s`]{0,32})[ \t]*\n([\s\S]*?)\n?^```[ \t]*$',
  multiLine: true,
);
final _link = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

/// What stands after a link in a sentence, and is not of it.
final _after = RegExp('[.,;:!?\'"。，；：！？、）】》」』]+\$');

/// What [text] says, with those [called] in it.
List<Block> blocksOf(String text, [List<Called> called = const []]) {
  final blocks = <Block>[];
  final left = [...called];
  var at = 0;
  final whole = text.trim();
  for (final code in _fence.allMatches(whole)) {
    // A fence stands on lines of its own, whose ends are not of the text.
    _inline(blocks, _cut(whole.substring(at, code.start), end: true), left);
    final language = code[1]!;
    blocks.add(Code(code[2]!, language: language.isEmpty ? null : language));
    at = code.end;
    if (at < whole.length && whole[at] == '\n') at++;
  }
  _inline(blocks, whole.substring(at), left);
  return blocks;
}

String _cut(String text, {required bool end}) =>
    end && text.endsWith('\n') ? text.substring(0, text.length - 1) : text;

/// Adds what [text], which has no code in it, says. [called] are those not
/// met yet: each is met once, in the order they were picked for one name.
void _inline(List<Block> blocks, String text, List<Called> called) {
  final words = StringBuffer();
  void flush() {
    if (words.isNotEmpty) blocks.add(Words('$words'));
    words.clear();
  }

  var at = 0;
  while (at < text.length) {
    if (text[at] == '@') {
      // The longest name that stands here: one may begin another.
      final here = [
        for (final c in called)
          if (text.startsWith(c.name, at + 1)) c,
      ]..sort((a, b) => b.name.length - a.name.length);
      if (here.firstOrNull case final who?) {
        called.remove(who);
        flush();
        blocks.add(who.dot == null ? const CallAll() : Call(who.dot!));
        at += 1 + who.name.length;
        continue;
      }
    }
    if (_link.matchAsPrefix(text, at) case final link?) {
      var url = link[0]!.replaceFirst(_after, '');
      // One bracket closes one that the address does not open.
      if (url.endsWith(')') && !url.contains('(')) {
        url = url.substring(0, url.length - 1);
      }
      if (Uri.tryParse(url)?.host.isNotEmpty ?? false) {
        flush();
        blocks.add(Link(url));
        at += url.length;
        continue;
      }
    }
    words.write(text[at++]);
  }
  flush();
}

/// [blocks] as they would be typed, to be changed; null if that would not
/// give the same blocks again, as for a link with words of its own.
({String text, List<Called> called})? typed(
  List<Block> blocks,
  String Function(String? dot) name,
) {
  final text = StringBuffer();
  final called = <Called>[];
  for (final (i, block) in blocks.indexed) {
    // Code has lines of its own.
    if (i > 0 && (block is Code || blocks[i - 1] is Code)) text.write('\n');
    switch (block) {
      case Words(text: final words):
        text.write(words);
      case Code(text: final code, :final language):
        text.write('```${language ?? ''}\n$code\n```');
      case Call(:final dot):
        called.add((name: name(dot), dot: dot));
        text.write('@${name(dot)}');
      case CallAll():
        called.add((name: name(null), dot: null));
        text.write('@${name(null)}');
      case Link(:final url):
        text.write(url);
      case Unknown():
        return null;
    }
  }
  return listEquals(blocksOf('$text', called), blocks)
      ? (text: '$text', called: called)
      : null;
}

/// [blocks] in one line, for a list or a notice.
String inOneLine(List<Block> blocks, String Function(String? dot) name) => [
  for (final block in blocks)
    switch (block) {
      Words(:final text) => text,
      Code(:final text) => ' $text ',
      Call(:final dot) => '@${name(dot)}',
      CallAll() => '@${name(null)}',
      Link(:final url, :final text) => text ?? url,
      Unknown() => '…',
    },
].join().replaceAll(RegExp(r'\s+'), ' ').trim();

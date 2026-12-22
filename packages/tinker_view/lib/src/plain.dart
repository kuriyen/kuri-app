/// The characters that turn the direction of writing around, that take no
/// room, or that control something.
final _hidden = RegExp(
  '[\\u0000-\\u0008\\u000b-\\u001f\\u007f-\\u009f\\u00ad\\u061c'
  '\\u200b-\\u200f\\u202a-\\u202e\\u2060-\\u206f\\ufeff\\ufff9-\\ufffb'
  '\\u{e0000}-\\u{e007f}]',
  unicode: true,
);

/// [text] with every character in sight that would show it as something else.
/// For what the person is asked to allow.
String undisguised(String text) => text.replaceAllMapped(_hidden, (m) {
  final code = m[0]!.runes.single.toRadixString(16).toUpperCase();
  return '[U+${code.padLeft(4, '0')}]';
});

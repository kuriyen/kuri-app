import 'package:flutter/painting.dart';

final _heading = RegExp(r'^#{1,6} +');
final _item = RegExp(r'^( *)[-*+] ');
final _tableRule = RegExp(r'^\|[-:| ]*-[-:| ]*$');
final _fence = RegExp(r'^ *(```|~~~)');
// None of its parts runs past where the next could begin, so a long line of
// brackets is read once and not once for each.
final _mark = RegExp(r'\*\*|`|\[([^\[\]]*)\]\(([^)\[]*)\)');

/// The assistant's words, which are Markdown, as text to look at: headings
/// and strong words in [strong], code in [code], list items with a bullet.
///
/// Nothing in them can be pressed. A link shows its address beside its text,
/// so that no word hides where it leads.
TextSpan markup(
  String markdown, {
  required TextStyle strong,
  required TextStyle code,
}) {
  final spans = <TextSpan>[];
  var fenced = false;
  var blank = false;
  for (var line in markdown.trim().split('\n')) {
    if (_fence.hasMatch(line)) {
      fenced = !fenced;
      continue;
    }
    if (!fenced && _tableRule.hasMatch(line)) continue;
    if (line.trim().isEmpty) {
      blank = true;
      continue;
    }
    if (spans.isNotEmpty) spans.add(TextSpan(text: blank ? '\n\n' : '\n'));
    blank = false;
    if (fenced) {
      spans.add(TextSpan(text: line, style: code));
      continue;
    }
    final heading = _heading.matchAsPrefix(line);
    if (heading != null) line = line.substring(heading.end);
    line = line.replaceFirstMapped(_item, (m) => '${m[1]}• ');
    _words(line, spans, strong, code, isStrong: heading != null);
  }
  return TextSpan(children: spans);
}

void _words(
  String line,
  List<TextSpan> spans,
  TextStyle strong,
  TextStyle code, {
  required bool isStrong,
}) {
  var isCode = false;
  var from = 0;
  void until(int end) {
    if (end > from) {
      final style = isCode ? code : (isStrong ? strong : null);
      spans.add(TextSpan(text: line.substring(from, end), style: style));
    }
  }

  for (final mark in _mark.allMatches(line)) {
    if (isCode && mark[0] != '`') continue;
    until(mark.start);
    from = mark.end;
    switch (mark[0]) {
      case '**':
        isStrong = !isStrong;
      case '`':
        isCode = !isCode;
      default:
        final text = mark[1] == mark[2] ? mark[1]! : '${mark[1]} (${mark[2]})';
        spans.add(TextSpan(text: text, style: isStrong ? strong : null));
    }
  }
  until(line.length);
}

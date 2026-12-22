import 'package:flutter/widgets.dart';

/// The shell's own words, in English and Chinese.
final class ShellWords {
  const ShellWords._({required this.open, required this.settings});

  static ShellWords of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  final String open;
  final String settings;

  static const en = ShellWords._(open: 'Open', settings: 'Settings');
  static const zh = ShellWords._(open: '打开', settings: '设置');
}

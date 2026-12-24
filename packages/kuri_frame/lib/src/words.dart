import 'package:flutter/widgets.dart';

/// The shell's own words, in English and Chinese.
final class ShellWords {
  const ShellWords._({
    required this.open,
    required this.settings,
    required this.more,
  });

  static ShellWords of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  final String open;
  final String settings;
  final String more;

  static const en = ShellWords._(
    open: 'Open',
    settings: 'Settings',
    more: 'More',
  );
  static const zh = ShellWords._(open: '打开', settings: '设置', more: '更多');
}

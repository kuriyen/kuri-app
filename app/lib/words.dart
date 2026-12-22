import 'package:flutter/widgets.dart';

/// The words of this page's own settings, in English and Chinese.
final class HomeWords {
  const HomeWords._({
    required this.pairedFor,
    required this.appearance,
    required this.system,
    required this.light,
    required this.dark,
    required this.thisApp,
    required this.askForAChange,
  });

  static HomeWords of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  final String Function(String who) pairedFor;
  final String appearance;
  final String system;
  final String light;
  final String dark;
  final String thisApp;
  final String askForAChange;

  static final en = HomeWords._(
    pairedFor: (who) => 'Paired for $who',
    appearance: 'Appearance',
    system: 'System',
    light: 'Light',
    dark: 'Dark',
    thisApp: 'This app',
    askForAChange: 'Ask for a change',
  );

  static final zh = HomeWords._(
    pairedFor: (who) => '为 $who 配对',
    appearance: '外观',
    system: '跟随系统',
    light: '浅色',
    dark: '深色',
    thisApp: '这个应用',
    askForAChange: '提出修改',
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_look/kai.dart';
import 'package:wabisabi/theme/typography.dart';
import 'package:wabisabi/theme/wab_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, theme) in [('light', wabLight), ('dark', wabDark)]) {
    test('all text is in WenKai, $name', () {
      for (final texts in [theme.textTheme, theme.primaryTextTheme]) {
        for (final style in [
          texts.displayLarge,
          texts.headlineMedium,
          texts.titleLarge,
          texts.titleMedium,
          texts.bodyLarge,
          texts.bodyMedium,
          texts.bodySmall,
          texts.labelLarge,
          texts.labelSmall,
          theme.appBarTheme.titleTextStyle,
          theme.appBarTheme.toolbarTextStyle,
        ]) {
          expect(style!.fontFamily, kWabHansKaiFamily);
          expect(style.fontFamilyFallback, kWabHansKaiFallback);
        }
      }
    });
  }

  test('the kit has the two fonts a page is served', () async {
    const at = 'packages/wabisabi/assets/fonts';
    final cut = await rootBundle.load('$at/WabKaiCommon-Regular.ttf');
    final whole = await rootBundle.load('$at/WabKai-Regular.ttf');
    expect(cut.lengthInBytes, inInclusiveRange(4 << 20, 6 << 20));
    expect(whole.lengthInBytes, greaterThan(10 << 20));
  });

  test('nothing is left in Material\'s own colours', () {
    for (final theme in [wabLight, wabDark]) {
      final its = ColorScheme.fromSeed(
        seedColor: const Color(0xFF6750A4),
        brightness: theme.brightness,
      );
      expect(theme.colorScheme.primary, isNot(its.primary));
      expect(
        theme.colorScheme.secondaryContainer,
        isNot(its.secondaryContainer),
      );
      expect(theme.colorScheme.surfaceContainer, theme.colorScheme.surface);
    }
  });
}

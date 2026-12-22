// The kit's theme with its WenKai as the face of all text, as the kit means
// it, and WenKai whole, which comes after the first frame.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;

import 'theme/typography.dart';
import 'theme/wab_colors.dart';
import 'theme/wab_theme.dart';

/// The theme, light and dark. The kit's own names WenKai only as the
/// fallback, which leaves Latin text in Material's Roboto.
final wabLight = _allKai(
  _allWab(
    WabTheme.materialTheme(lightTheme: true),
    WabColors.light(),
    onInverse: WabColors.dark().accentColor,
  ),
);
final wabDark = _allKai(
  _allWab(
    WabTheme.materialTheme(lightTheme: false),
    WabColors.dark(),
    onInverse: WabColors.light().sealColor,
  ),
);

/// The kit names some of Material's colours and leaves the others at
/// Material's own, a purple: what is chosen, bars, outlines. [onInverse] is
/// what is pressed on a bar in the colours of the other brightness.
ThemeData _allWab(ThemeData t, WabColors wab, {required Color onInverse}) {
  Color over(Color c, double alpha) =>
      Color.alphaBlend(c.withValues(alpha: alpha), wab.surfaceColor);
  final chosen = over(wab.accentColor, 0.22);
  return t.copyWith(
    colorScheme: t.colorScheme.copyWith(
      // The accent is a light gold in both: only dark letters are read on it.
      onPrimary: WabColors.dark().surfaceColor,
      primaryContainer: chosen,
      onPrimaryContainer: wab.textColor,
      secondaryContainer: chosen,
      onSecondaryContainer: wab.textColor,
      onSurfaceVariant: over(wab.textColor, 0.75),
      outline: wab.hintColor,
      outlineVariant: wab.lineColor,
      surfaceTint: Colors.transparent,
      inverseSurface: wab.textColor,
      onInverseSurface: wab.surfaceColor,
      inversePrimary: onInverse,
      surfaceContainerLowest: wab.surfaceColor,
      surfaceContainerLow: wab.surfaceColor,
      surfaceContainer: wab.surfaceColor,
      surfaceContainerHigh: over(wab.textColor, 0.04),
      surfaceContainerHighest: over(wab.textColor, 0.08),
    ),
  );
}

ThemeData _allKai(ThemeData t) {
  // WabKai is only WenKai's Latin cut here, so every style names the chain
  // that goes on to the whole font (README.md).
  TextStyle? kai(TextStyle? s) => s?.copyWith(
    fontFamily: kWabKaiFamily,
    fontFamilyFallback: kWabKaiFallback,
  );
  TextTheme all(TextTheme tt) =>
      tt.apply(fontFamily: kWabKaiFamily, fontFamilyFallback: kWabKaiFallback);
  return t.copyWith(
    textTheme: all(t.textTheme),
    primaryTextTheme: all(t.primaryTextTheme),
    appBarTheme: t.appBarTheme.copyWith(
      titleTextStyle:
          kai(t.appBarTheme.titleTextStyle) ?? kai(t.textTheme.titleLarge),
      toolbarTextStyle:
          kai(t.appBarTheme.toolbarTextStyle) ?? kai(t.textTheme.bodyMedium),
    ),
  );
}

/// WenKai whole: 15 MB, so it is fetched only once the first frame is
/// drawn. Until it is in, text in the theme is drawn in WabKai's Latin cut,
/// and any other character in the fallback fonts the page serves (Noto);
/// once it is in, the engine lays text out again with it.
Future<void> loadFullKai() async {
  await WidgetsBinding.instance.endOfFrame;
  try {
    await (FontLoader(kWabKaiFullFamily)..addFont(
          rootBundle.load('packages/wabisabi/fonts/WabKai-Regular.ttf'),
        ))
        .load();
  } catch (e) {
    // The fallback fonts stand in; nothing else depends on it.
    debugPrint('WenKai not loaded: $e');
  }
}

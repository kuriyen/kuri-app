// The kit's theme with its WenKai as the face of all text, as the kit means
// it, and WenKai whole, which comes after the first frame.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:wabisabi/theme/typography.dart';
import 'package:wabisabi/theme/wab_colors.dart';
import 'package:wabisabi/theme/wab_theme.dart';

/// The theme, light and dark. The kit's own names its faces only as the
/// fallback, which leaves Latin text in Material's Roboto, and draws Chinese
/// in another one first.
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
  TextStyle? kai(TextStyle? s) => s?.copyWith(
    fontFamily: kWabHansKaiFamily,
    fontFamilyFallback: kWabHansKaiFallback,
  );
  TextTheme all(TextTheme tt) => tt.apply(
    fontFamily: kWabHansKaiFamily,
    fontFamilyFallback: kWabHansKaiFallback,
  );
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

/// Where the kit keeps WenKai whole.
@visibleForTesting
const fullKai = 'packages/wabisabi/assets/fonts/WabKai-Regular.ttf';

/// WenKai whole, for a page: 15 MB, so `tools/build-page.sh` keeps it from
/// loading before the first frame, and this fetches it after. Until it is in,
/// text is drawn in the kit's Latin cut of it, and any other character in the
/// fallback fonts the page serves (Noto); then it is laid out again.
///
/// The kit's own loader would fetch its other faces too, 80 MB in all, and
/// WenKai alone has every character these pages draw it for.
Future<void> loadFullKai() async {
  if (!kIsWeb) return; // The engine has it already.
  await WidgetsBinding.instance.endOfFrame;
  try {
    await (FontLoader(
      kWabHansKaiFamily,
    )..addFont(rootBundle.load(fullKai))).load();
  } catch (e) {
    // The fallback fonts stand in; nothing else depends on it.
    debugPrint('WenKai not loaded: $e');
  }
}

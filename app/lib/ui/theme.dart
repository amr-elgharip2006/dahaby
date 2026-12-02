import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Dahaby's brand colours: the same gold in light and dark mode.
abstract final class Brand {
  static const gold = Color(0xFFC8961E);

  /// Dark brown used for text and marks that sit on gold.
  static const ink = Color(0xFF2B1F00);

  /// The gold of the logo and the headline cards. Text on it is [ink].
  static const goldGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFF6DC8C), Color(0xFFE9BE4C), Color(0xFFC99416)],
  );
}

/// Market colours that are not part of Material's scheme.
class MarketColors extends ThemeExtension<MarketColors> {
  const MarketColors({
    required this.gain,
    required this.loss,
    required this.flat,
    required this.silver,
    required this.panel,
    required this.line,
  });

  /// Up moves and profit.
  final Color gain;

  /// Down moves and loss.
  final Color loss;

  /// No move.
  final Color flat;
  final Color silver;

  /// Background of the ticker and the table headers.
  final Color panel;

  /// Hairlines between rows.
  final Color line;

  static const light = MarketColors(
    gain: Color(0xFF079455),
    loss: Color(0xFFE5383B),
    flat: Color(0xFF7A8294),
    silver: Color(0xFF8A94A6),
    panel: Color(0xFF151922),
    line: Color(0xFFEDEEF1),
  );
  static const dark = MarketColors(
    gain: Color(0xFF3CCB7F),
    loss: Color(0xFFFF6464),
    flat: Color(0xFF8A90A0),
    silver: Color(0xFFB4BECC),
    panel: Color(0xFF07090D),
    line: Color(0xFF20242E),
  );

  static MarketColors of(BuildContext context) =>
      Theme.of(context).extension<MarketColors>() ?? light;

  /// Green for up, red for down, grey for no move or unknown.
  Color forChange(double? change) => change == null || change.abs() < 1e-9
      ? flat
      : change > 0
      ? gain
      : loss;

  @override
  MarketColors copyWith({
    Color? gain,
    Color? loss,
    Color? flat,
    Color? silver,
    Color? panel,
    Color? line,
  }) => MarketColors(
    gain: gain ?? this.gain,
    loss: loss ?? this.loss,
    flat: flat ?? this.flat,
    silver: silver ?? this.silver,
    panel: panel ?? this.panel,
    line: line ?? this.line,
  );

  @override
  MarketColors lerp(MarketColors? other, double t) {
    if (other == null) return this;
    return MarketColors(
      gain: Color.lerp(gain, other.gain, t)!,
      loss: Color.lerp(loss, other.loss, t)!,
      flat: Color.lerp(flat, other.flat, t)!,
      silver: Color.lerp(silver, other.silver, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      line: Color.lerp(line, other.line, t)!,
    );
  }
}

/// Digits that line up in columns, like a market board.
const tabular = [FontFeature.tabularFigures()];

/// The app theme: a clean trading-board look. Cool grey and white in light
/// mode, deep navy in dark mode, gold for the brand and green/red for moves.
ThemeData dahabyTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Brand.gold,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFFEDC25E) : const Color(0xFFA8770A),
        onPrimary: dark ? const Color(0xFF231800) : Colors.white,
        primaryContainer: dark
            ? const Color(0xFF3A2E10)
            : const Color(0xFFFBF0D4),
        onPrimaryContainer: dark
            ? const Color(0xFFF6DC8C)
            : const Color(0xFF4A3500),
        // Neutral greys with a hint of warmth, not navy.
        surface: dark ? const Color(0xFF0A0B0E) : const Color(0xFFF5F5F7),
        surfaceContainerLowest: dark ? const Color(0xFF15171C) : Colors.white,
        surfaceContainerLow: dark ? const Color(0xFF15171C) : Colors.white,
        surfaceContainer: dark ? const Color(0xFF181B21) : Colors.white,
        surfaceContainerHigh: dark
            ? const Color(0xFF20232B)
            : const Color(0xFFEBEBEF),
        surfaceContainerHighest: dark
            ? const Color(0xFF292D36)
            : const Color(0xFFE2E3E8),
        onSurface: dark ? const Color(0xFFF1F2F5) : const Color(0xFF111318),
        onSurfaceVariant: dark
            ? const Color(0xFF9096A3)
            : const Color(0xFF6B7080),
        outline: dark ? const Color(0xFF3A3F4B) : const Color(0xFFCDD0D8),
        outlineVariant: dark
            ? const Color(0xFF23262E)
            : const Color(0xFFE6E7EC),
      );

  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: 'Cairo',
    scaffoldBackgroundColor: scheme.surface,
    extensions: [dark ? MarketColors.dark : MarketColors.light],
  );
  final text = base.textTheme;
  final border = BorderSide(color: scheme.outlineVariant);
  OutlineInputBorder input(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    // Feels like a phone app, not a web page: iOS-style page slides,
    // a soft press highlight instead of ink ripples.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
      },
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: scheme.onSurface.withValues(alpha: 0.05),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: border,
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      height: 66,
      elevation: 0,
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelSmall?.copyWith(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.onSurface
              : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: input(scheme.outlineVariant),
      enabledBorder: input(scheme.outlineVariant),
      focusedBorder: input(scheme.primary, 1.6),
      errorBorder: input(scheme.error),
      focusedErrorBorder: input(scheme.error, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.onSurface,
      secondarySelectedColor: scheme.onSurface,
      checkmarkColor: scheme.surface,
      showCheckmark: false,
      side: border,
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: text.labelLarge?.copyWith(
        color: scheme.surface,
        fontWeight: FontWeight.w700,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: scheme.surfaceContainerLowest,
        selectedBackgroundColor: scheme.primaryContainer,
        selectedForegroundColor: scheme.onPrimaryContainer,
        side: border,
        visualDensity: VisualDensity.compact,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

/// Scrolling like a phone: bounce at the ends, no scrollbars, and drag with
/// a mouse or trackpad too (for the web build).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

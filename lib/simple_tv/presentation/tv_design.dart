/* Simple TV - GPL-3.0-or-later */

import 'dart:math' as math;

import 'package:flutter/material.dart';

abstract final class TvColors {
  static const ink = Color(0xFFF7F7F4);

  /// Text on an ink fill (a focused tab or button).
  static const onInk = Color(0xFF0E1116);
  static const muted = Color(0xB8FFFFFF);
  static const faint = Color(0x75FFFFFF);
  static const accent = Color(0xFFB9D9F3);
  static const surface = Color(0xA6171C24);
  static const surfaceStrong = Color(0xE010141B);
  static const focus = Color(0xFFF7F7F2);
  static const matte = Color(0xFF10151D);

  /// The page colour under a hero, and the bottom of every hero scrim.
  static const base = Color(0xFF0A0D12);

  /// Marks what comes from the viewer's Ruh account.
  static const ruh = Color(0xFF1EE87B);

  /// The translucent fill of the top bar and the Settings glyph.
  static const glass = Color(0x940C0F14);

  /// The light fill of the current (unfocused) tab.
  static const glassCurrent = Color(0x24FFFFFF);

  /// The one-pixel edge on cards, tiles and chrome.
  static const hairline = Color(0x1AFFFFFF);

  /// Small pills: a shelf's source badge, a button at rest.
  static const pill = Color(0x17FFFFFF);

  /// A card before its artwork arrives.
  static const cardBase = Color(0xFF1A1F27);
}

/// The landscape card's design size, on New's rows and For You's: four
/// and a quarter fit across the screen.
abstract final class TvCard {
  static const width = 390.0;
  static const height = 219.0;

  /// The space between two cards in a row.
  static const gap = 24.0;
}

abstract final class TvFonts {
  static const family = 'Figtree';
}

/// A text style in the launcher's typeface. Figtree ships as one variable
/// font file, and a weight inside it is reached only through its `wght`
/// axis, so every style sets the axis alongside the weight.
TextStyle tvText({
  required double size,
  FontWeight weight = FontWeight.w400,
  Color color = TvColors.ink,
  double? height,
  double? letterSpacing,
  bool tabularFigures = false,
}) =>
    TextStyle(
      fontFamily: TvFonts.family,
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures:
          tabularFigures ? const [FontFeature.tabularFigures()] : null,
    );

@immutable
class TvMetrics {
  const TvMetrics._({
    required this.canvasSize,
    required this.scale,
  });

  factory TvMetrics.fromAvailable(Size available) {
    final width = math.min(available.width, available.height * 16 / 9);
    final height = width * 9 / 16;
    return TvMetrics._(
      canvasSize: Size(width, height),
      scale: width / 1920,
    );
  }

  final Size canvasSize;
  final double scale;

  double px(double designPixels) => designPixels * scale;

  double get safeX => px(72);
  double get safeY => px(48);
  double get upperHeight => px(540);
  double get shelfTitleGap => px(30);
  double get shelfGap => px(30);
  double get focusPadding => px(12);
  double get cornerRadius => px(14);
}

ThemeData buildTvTheme() {
  TextStyle style(
    FontWeight weight, {
    Color color = TvColors.ink,
    double? letterSpacing,
  }) =>
      TextStyle(
        fontFamily: TvFonts.family,
        fontWeight: weight,
        fontVariations: [FontVariation('wght', weight.value.toDouble())],
        color: color,
        letterSpacing: letterSpacing,
      );
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Colors.black,
    fontFamily: TvFonts.family,
    colorScheme: const ColorScheme.dark(
      primary: TvColors.ink,
      secondary: TvColors.accent,
      surface: TvColors.surfaceStrong,
    ),
    textTheme: TextTheme(
      displayLarge: style(FontWeight.w300, letterSpacing: -1.4),
      headlineMedium: style(FontWeight.w500, letterSpacing: -0.5),
      headlineSmall: style(FontWeight.w600),
      titleLarge: style(FontWeight.w600),
      titleMedium: style(FontWeight.w500),
      bodyLarge: style(FontWeight.w400),
      bodyMedium: style(FontWeight.w400, color: TvColors.muted),
      labelLarge: style(FontWeight.w700, letterSpacing: 0.5),
    ),
    useMaterial3: true,
  );
}

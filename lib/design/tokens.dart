import 'dart:io' show Platform;

import 'package:core_model/core_model.dart';
import 'package:flutter/material.dart';

/// Colour tokens. Neutral surfaces, one accent, and method colours as the
/// only other hues (also reused for JSON syntax and status).
@immutable
class FbColors extends ThemeExtension<FbColors> {
  const FbColors({
    required this.background,
    required this.surface,
    required this.raised,
    required this.sunken,
    required this.hairline,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.green,
    required this.blue,
    required this.amber,
    required this.red,
    required this.violet,
    required this.scrim,
  });

  static const light = FbColors(
    background: Color(0xFFF6F6F7),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    sunken: Color(0xFFEFEFF1),
    hairline: Color(0xFFE3E3E7),
    text: Color(0xFF111114),
    textSecondary: Color(0xFF666673),
    textTertiary: Color(0xFF9D9DA8),
    accent: Color(0xFF5B57E8),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0x1A5B57E8),
    green: Color(0xFF16875A),
    blue: Color(0xFF2563EB),
    amber: Color(0xFFB7791F),
    red: Color(0xFFD13A3A),
    violet: Color(0xFF8B5CF6),
    scrim: Color(0x52000000),
  );

  static const dark = FbColors(
    background: Color(0xFF0B0B0D),
    surface: Color(0xFF131316),
    raised: Color(0xFF1B1B1F),
    sunken: Color(0xFF0F0F12),
    hairline: Color(0xFF26262C),
    text: Color(0xFFF2F2F5),
    textSecondary: Color(0xFF9E9EAA),
    textTertiary: Color(0xFF66666F),
    accent: Color(0xFF8B88FF),
    onAccent: Color(0xFF0B0B0D),
    accentSoft: Color(0x248B88FF),
    green: Color(0xFF3DD68C),
    blue: Color(0xFF6AA1FF),
    amber: Color(0xFFF2B84B),
    red: Color(0xFFFF6B6B),
    violet: Color(0xFFB39BFF),
    scrim: Color(0x8A000000),
  );

  final Color background;
  final Color surface;
  final Color raised;
  final Color sunken;
  final Color hairline;
  final Color text;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color green;
  final Color blue;
  final Color amber;
  final Color red;
  final Color violet;
  final Color scrim;

  Color method(HttpMethod m) => switch (m) {
    HttpMethod.get => green,
    HttpMethod.post => blue,
    HttpMethod.put => amber,
    HttpMethod.patch => violet,
    HttpMethod.delete => red,
    HttpMethod.head || HttpMethod.options => textSecondary,
  };

  Color status(int code) => switch (code) {
    >= 200 && < 300 => green,
    >= 300 && < 400 => blue,
    >= 400 && < 500 => amber,
    >= 500 => red,
    _ => textSecondary,
  };

  // JSON syntax
  Color get jsonKey => text;
  Color get jsonString => green;
  Color get jsonNumber => blue;
  Color get jsonBool => amber;
  Color get jsonNull => textTertiary;

  @override
  FbColors copyWith() => this;

  @override
  FbColors lerp(FbColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return FbColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      raised: l(raised, other.raised),
      sunken: l(sunken, other.sunken),
      hairline: l(hairline, other.hairline),
      text: l(text, other.text),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentSoft: l(accentSoft, other.accentSoft),
      green: l(green, other.green),
      blue: l(blue, other.blue),
      amber: l(amber, other.amber),
      red: l(red, other.red),
      violet: l(violet, other.violet),
      scrim: l(scrim, other.scrim),
    );
  }
}

/// 8-point spacing grid.
abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class Radii {
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double pill = 999;
  static const sheet = BorderRadius.vertical(top: Radius.circular(20));
}

/// Every animation shows a state change, lasts 150–250 ms, and eases out.
abstract final class Motion {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 250);
  static const Curve ease = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeOutQuart;
}

/// Monospace for JSON and code: the platform's own, so nothing is bundled.
abstract final class Mono {
  static String get family => Platform.isIOS || Platform.isMacOS ? 'Menlo' : 'monospace';
  static const fallback = ['Menlo', 'Roboto Mono', 'Courier', 'monospace'];

  static TextStyle style({double size = 13, Color? color, FontWeight weight = FontWeight.w400, double height = 1.35}) =>
      TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        color: color,
        fontWeight: weight,
        height: height,
        letterSpacing: -0.1,
      );
}

extension FbThemeX on BuildContext {
  FbColors get fb => Theme.of(this).extension<FbColors>()!;
  TextTheme get text => Theme.of(this).textTheme;

  /// Honours the OS "reduce motion" setting: animations become instant.
  Duration motion(Duration d) => MediaQuery.disableAnimationsOf(this) ? Duration.zero : d;
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}

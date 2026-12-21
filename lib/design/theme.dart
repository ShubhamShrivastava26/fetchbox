import 'package:fetchbox/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? FbColors.dark : FbColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.red,
    onError: Colors.white,
    surface: c.surface,
    onSurface: c.text,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.raised,
    surfaceContainerHighest: c.sunken,
    onSurfaceVariant: c.textSecondary,
    outline: c.hairline,
    outlineVariant: c.hairline,
    shadow: Colors.black,
    scrim: c.scrim,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    splashFactory: InkSparkle.splashFactory,
  );

  TextStyle t(TextStyle? s, {double? size, FontWeight? w, double? ls, Color? color, double? h}) =>
      (s ?? const TextStyle()).copyWith(
        fontSize: size,
        fontWeight: w,
        letterSpacing: ls,
        color: color ?? c.text,
        height: h,
      );

  final tt = base.textTheme;
  final textTheme = tt.copyWith(
    displaySmall: t(tt.displaySmall, size: 34, w: FontWeight.w700, ls: -0.8, h: 1.1),
    headlineSmall: t(tt.headlineSmall, size: 22, w: FontWeight.w700, ls: -0.4),
    titleLarge: t(tt.titleLarge, size: 20, w: FontWeight.w600, ls: -0.3),
    titleMedium: t(tt.titleMedium, size: 16, w: FontWeight.w600, ls: -0.2),
    titleSmall: t(tt.titleSmall, size: 13, w: FontWeight.w600, ls: 0, color: c.textSecondary),
    bodyLarge: t(tt.bodyLarge, size: 16, w: FontWeight.w400, ls: -0.1),
    bodyMedium: t(tt.bodyMedium, size: 14, w: FontWeight.w400, ls: -0.05),
    bodySmall: t(tt.bodySmall, size: 12, w: FontWeight.w400, ls: 0, color: c.textSecondary),
    labelLarge: t(tt.labelLarge, size: 15, w: FontWeight.w600, ls: -0.1),
    labelMedium: t(tt.labelMedium, size: 13, w: FontWeight.w500, ls: 0),
    labelSmall: t(tt.labelSmall, size: 11, w: FontWeight.w600, ls: 0.4, color: c.textSecondary),
  );

  final overlay = brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

  return base.copyWith(
    scaffoldBackgroundColor: c.background,
    canvasColor: c.background,
    textTheme: textTheme,
    extensions: [c],
    dividerColor: c.hairline,
    dividerTheme: DividerThemeData(color: c.hairline, thickness: 0.5, space: 0.5),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      foregroundColor: c.text,
      titleTextStyle: textTheme.titleMedium,
    ),
    iconTheme: IconThemeData(color: c.text, size: 22),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.sunken,
      hintStyle: TextStyle(color: c.textTertiary, fontWeight: FontWeight.w400),
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.m),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.m), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.m), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.m),
        borderSide: BorderSide(color: c.accent, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.m),
        borderSide: BorderSide(color: c.red, width: 1.2),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accent.withValues(alpha: 0.25),
      selectionHandleColor: c.accent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: Radii.sheet),
      showDragHandle: false,
      modalBarrierColor: c.scrim,
      elevation: 0,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: brightness == Brightness.dark ? c.raised : const Color(0xFF1C1C21),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
      actionTextColor: brightness == Brightness.dark ? c.accent : const Color(0xFFA9A7FF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)),
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.l),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.m),
        side: BorderSide(color: c.hairline, width: 0.5),
      ),
      textStyle: textTheme.bodyMedium,
      menuPadding: const EdgeInsets.symmetric(vertical: Space.xs),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.text, borderRadius: BorderRadius.circular(Radii.s)),
      textStyle: TextStyle(color: c.background, fontSize: 12),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbColor: WidgetStateProperty.resolveWith((s) => Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.hairline),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: c.textTertiary, width: 1.4),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : Colors.transparent,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.hairline),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

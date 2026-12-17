import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_interaction.dart';
import 'app_palette.dart';
import 'app_spacing.dart';
import 'app_typography.dart';
import 'brand_colors.dart';

export 'app_interaction.dart';
export 'app_palette.dart';
export 'app_spacing.dart';
export 'app_typography.dart';

abstract final class AppTheme {
  // Bir kez kurulur: MaterialApp tema ya da dil değişince yeniden çizilir; her seferinde iki tam ThemeData kurmak ve
  // alan alan karşılaştırmak gereksiz.
  static final ThemeData light = _build(AppPalette.light);
  static final ThemeData dark = _build(AppPalette.dark);

  /// Marka renkleri uygulanmış tema (tema rengi: `ThemeColorController`); renkler boşsa [light] / [dark]. Son kurulan
  /// saklanır: renk değişmedikçe yeniden kurulmaz.
  static ThemeData lightFor(BrandColors colors) => colors.isEmpty ? light : _lightMemo.of(colors, AppPalette.light);
  static ThemeData darkFor(BrandColors colors) => colors.isEmpty ? dark : _darkMemo.of(colors, AppPalette.dark);

  static final _lightMemo = _ThemeMemo();
  static final _darkMemo = _ThemeMemo();

  static ThemeData _build(AppPalette p) {
    final brightness = p.isDark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.teal,
      onPrimary: p.isDark ? p.bg : p.paper,
      secondary: p.secondary,
      onSecondary: p.onTile,
      tertiary: p.buanFill,
      onTertiary: p.onBuan,
      error: p.errorText,
      onError: p.paper,
      surface: p.sf,
      onSurface: p.ink,
      surfaceContainerHighest: p.sf2,
      outline: p.line,
      outlineVariant: p.line,
      shadow: p.shadowColor,
      scrim: p.scrim,
    );
    final text = AppTypography.textTheme(p.ink, p.mut);
    final ix = AppInteraction.of(p);
    final inkOverlay = ix.overlayFor(p.ink);
    final tealOverlay = ix.overlayFor(p.teal);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      fontFamily: AppFonts.body,
      textTheme: text,
      extensions: [p, ix],
      // Etkileşim durumları (app_interaction.dart): InkWell / ListTile vb. bu renkleri, düğmeler aşağıdaki
      // `overlayColor`'ı kullanır; kendi bileşenlerimiz `Pressable` ile aynısını uygular.
      splashFactory: InkSparkle.splashFactory,
      splashColor: p.ink.withValues(alpha: ix.pressedOpacity),
      highlightColor: p.ink.withValues(alpha: ix.pressedOpacity / 2),
      focusColor: p.ink.withValues(alpha: ix.focusOpacity),
      hoverColor: p.ink.withValues(alpha: ix.hoverOpacity),
      textButtonTheme: TextButtonThemeData(style: ButtonStyle(overlayColor: tealOverlay)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: ButtonStyle(overlayColor: tealOverlay)),
      iconButtonTheme: IconButtonThemeData(style: ButtonStyle(overlayColor: inkOverlay)),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.teal,
        selectionColor: p.teal.withValues(alpha: .28),
        selectionHandleColor: p.teal,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(AppRadii.sm)),
        textStyle: AppTypography.body(13, weight: FontWeight.w800, color: p.onChip),
        waitDuration: const Duration(milliseconds: 400),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.ink,
        titleTextStyle: AppTypography.pageTitle.copyWith(color: p.ink),
        systemOverlayStyle: p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.sf,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.sf,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.sf,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: AppTypography.body(16, weight: FontWeight.w600, color: p.mut),
        // Tek durum-duyarlı çerçeve: `border: InputBorder.none` / `.collapsed` veren özel alanlar
        // (OTP kutuları, yüzen etiketli alan) temanın çerçevesini devralmaz.
        border: WidgetStateInputBorder.resolveWith((states) {
          if (states.contains(WidgetState.error)) return _border(p.errorText);
          if (states.contains(WidgetState.focused)) return _border(p.teal);
          // Alanın sınırı zeminde ≥ 3:1 görünür (WCAG 1.4.11): beyaz alan krem zeminde tek başına seçilmez.
          if (states.contains(WidgetState.disabled)) return _border(p.line);
          return _border(p.borderStrong);
        }),
        errorStyle: AppTypography.body(12, weight: FontWeight.w800, color: p.errorText),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.paper : p.borderStrong),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.teal : p.sf2),
        // Kapalıyken iz çerçevesi zeminde ≥ 3:1 (WCAG 1.4.11); açıkken dolgu yeter.
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : p.borderStrong),
        overlayColor: tealOverlay,
      ),
      checkboxTheme: CheckboxThemeData(
        overlayColor: tealOverlay,
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.teal : Colors.transparent),
        side: BorderSide(color: p.borderStrong, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.chip,
        contentTextStyle: AppTypography.body(14, weight: FontWeight.w800, color: p.onChip),
        closeIconColor: p.onChip,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );
  }

  static OutlineInputBorder _border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: c, width: 2),
      );
}

/// Son kurulan markalı tema.
final class _ThemeMemo {
  BrandColors? _colors;
  ThemeData? _theme;

  ThemeData of(BrandColors colors, AppPalette base) {
    final cached = _theme;
    if (cached != null && colors == _colors) return cached;
    _colors = colors;
    return _theme = AppTheme._build(colors.applyTo(base));
  }
}

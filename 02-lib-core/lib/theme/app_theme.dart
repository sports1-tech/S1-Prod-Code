import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// sports1 — deep blue and white, matching the homepage hero.
///
/// Brand chrome is #07518A on white. Red stays only for live matches and errors.
final class _InstantPageTransitionsBuilder extends PageTransitionsBuilder {
  const _InstantPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

class AppColors {
  static const brand = Color(0xFF07518A);
  static const ink = brand;
  static const inkSoft = Color(0xFF053E68);
  static const court = brand;
  static const courtDark = Color(0xFF053E68);
  static const lime = brand;
  static const live = Color(0xFFEF4444);
  static const blue = brand;
  static const orange = Color(0xFF4C6F8C);
  static const background = Colors.white;
  static const surface = Colors.white;
  static const surfaceMuted = Color(0xFFF3F7FB);
  static const textPrimary = Color(0xFF0C2340);
  static const textSecondary = Color(0xFF4C6F8C);
  static const divider = Color(0xFFD6E2EE);

  /// First colour of a former light/dark pair. Dark mode is no longer offered.
  static Color pick(Color light, Color dark) => light;

  /// Dark fill behind white text (selected chips, badges).
  static const navyFill = brand;

  /// Solid CTA: blue fill with white type.
  static const buttonBg = brand;

  /// Label / icon colour on [buttonBg] and other filled CTAs.
  static const buttonFg = Colors.white;

  /// Pastel tint background.
  static Color tint(Color light) => light;

  // Legacy aliases used across older widgets
  /// Body text. Do not use as a button fill — use [buttonBg] / [ink] so
  /// labels stay readable.
  static const navy = textPrimary;
  static const navyDark = inkSoft;
  static const indigo = courtDark;
  static const green = court;
  static const red = live;
}

abstract final class AppTheme {
  static ThemeData light() => _build();

  static ThemeData _build() {
    const primary = AppColors.ink;
    const onPrimary = Colors.white;
    final scheme = ColorScheme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: onPrimary,
      secondary: AppColors.court,
      onSecondary: Colors.white,
      error: AppColors.live,
      onError: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      surfaceContainerHighest: AppColors.surfaceMuted,
      outline: AppColors.divider,
      outlineVariant: AppColors.divider,
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.surface,
      // A zoom transition replays the whole page, which stutters on a phone
      // when opening Tournaments. Show the next page immediately.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _InstantPageTransitionsBuilder(),
          TargetPlatform.iOS: _InstantPageTransitionsBuilder(),
          TargetPlatform.macOS: _InstantPageTransitionsBuilder(),
          TargetPlatform.linux: _InstantPageTransitionsBuilder(),
          TargetPlatform.windows: _InstantPageTransitionsBuilder(),
          TargetPlatform.fuchsia: _InstantPageTransitionsBuilder(),
        },
      ),
      dialogTheme: DialogThemeData(backgroundColor: AppColors.surface),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        textStyle: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      bottomSheetTheme:
          BottomSheetThemeData(backgroundColor: AppColors.surface),
    );

    final textTheme = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    );

    final ctaShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final ctaPadding =
        const EdgeInsets.symmetric(horizontal: 22, vertical: 14);
    final ctaText =
        textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700);

    ButtonStyle filledStyle({Color? background}) => ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return (background ?? AppColors.buttonBg).withValues(alpha: 0.38);
            }
            return background ?? AppColors.buttonBg;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            final fg = AppColors.buttonFg;
            if (states.contains(WidgetState.disabled)) {
              return fg.withValues(alpha: 0.7);
            }
            return fg;
          }),
          iconColor: WidgetStatePropertyAll(AppColors.buttonFg),
          elevation: const WidgetStatePropertyAll(0),
          padding: WidgetStatePropertyAll(ctaPadding),
          shape: WidgetStatePropertyAll(ctaShape),
          textStyle: WidgetStatePropertyAll(ctaText),
        );

    return base.copyWith(
      textTheme: textTheme,
      dividerColor: AppColors.divider,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.ink,
        foregroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.white),
        actionsIconTheme: IconThemeData(color: Colors.white),
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(style: filledStyle()),
      elevatedButtonTheme: ElevatedButtonThemeData(style: filledStyle()),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
          iconColor: const WidgetStatePropertyAll(AppColors.ink),
          side: const WidgetStatePropertyAll(
            BorderSide(
              color: AppColors.divider,
              width: 1.5,
            ),
          ),
          padding: WidgetStatePropertyAll(ctaPadding),
          shape: WidgetStatePropertyAll(ctaShape),
          textStyle: WidgetStatePropertyAll(ctaText),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: const WidgetStatePropertyAll(AppColors.courtDark),
          iconColor: const WidgetStatePropertyAll(AppColors.courtDark),
          textStyle: WidgetStatePropertyAll(ctaText),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.buttonBg,
        foregroundColor: AppColors.buttonFg,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: const WidgetStatePropertyAll(AppColors.ink),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.buttonFg;
            return AppColors.ink;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return AppColors.buttonBg;
            }
            return AppColors.surfaceMuted;
          }),
          iconColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return AppColors.buttonFg;
            return AppColors.ink;
          }),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceMuted,
        selectedColor: AppColors.buttonBg,
        labelStyle: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
        secondaryLabelStyle: TextStyle(
          color: AppColors.buttonFg,
          fontWeight: FontWeight.w700,
        ),
        checkmarkColor: AppColors.buttonFg,
        side: BorderSide(color: AppColors.divider),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceMuted,
        hintStyle:
            textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        labelStyle: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.court, width: 1.6),
        ),
      ),
    );
  }
}

abstract final class Fmt {
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

  static String dateShort(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  static const _weekdays = [
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
  ];

  static String weekdayDate(DateTime d) =>
      '${_weekdays[d.weekday - 1]}, ${date(d)}';

  static String time12(DateTime d) {
    final suffix = d.hour >= 12 ? 'pm' : 'am';
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour:$minute $suffix';
  }

  static String scheduleWhen(DateTime d) => '${weekdayDate(d)} · ${time12(d)}';

  static String dateTime(DateTime d) {
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '${date(d)} · $h:$m';
  }

  static String range(DateTime a, DateTime b) {
    if (a.year == b.year) return '${dateShort(a)} - ${dateShort(b)} ${b.year}';
    return '${date(a)} - ${date(b)}';
  }

  /// Relative time for feed timestamps (e.g. "2h", "3d").
  static String timeAgo(DateTime then) {
    final diff = DateTime.now().difference(then);
    if (diff.inSeconds < 60) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return dateShort(then);
  }
}

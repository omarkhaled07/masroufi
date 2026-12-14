import 'package:flutter/material.dart';

/// Three visual directions for the app. Each one is a whole system: palette,
/// type scale, card and number treatment, and spacing.
enum StyleId { calm, ledger, night }

class Design {
  const Design({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.danger,
    required this.radius,
    required this.numberStyle,
    required this.bigNumberStyle,
    required this.cardPadding,
    required this.cardGap,
    required this.border,
  });

  final StyleId id;
  final String nameAr;
  final String nameEn;
  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color danger;
  final double radius;
  final TextStyle numberStyle;
  final TextStyle bigNumberStyle;
  final EdgeInsets cardPadding;
  final double cardGap;
  final Color? border;

  ThemeData theme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: background.computeLuminance() < 0.5
          ? Brightness.dark
          : Brightness.light,
    ).copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accentSoft,
      onPrimaryContainer: ink,
      surface: surface,
      onSurface: ink,
      error: danger,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      cardColor: surface,
      hintColor: muted,
      dividerColor: border ?? muted.withValues(alpha: 0.2),
      fontFamily: 'Roboto',
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: border == null ? BorderSide.none : BorderSide(color: border!),
        ),
      ),
      textTheme: TextTheme(
        headlineSmall: bigNumberStyle.copyWith(color: ink),
        titleLarge: numberStyle.copyWith(color: ink),
        titleMedium: numberStyle.copyWith(fontSize: numberStyle.fontSize! - 3),
        bodyMedium: TextStyle(color: ink, fontSize: 14),
        bodySmall: TextStyle(color: muted, fontSize: 12),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onAccent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: accentSoft,
        side: border == null
            ? BorderSide(color: muted.withValues(alpha: 0.35))
            : BorderSide(color: border!),
        labelStyle: TextStyle(color: ink, fontWeight: FontWeight.w600),
        secondaryLabelStyle: TextStyle(color: ink, fontWeight: FontWeight.w600),
        showCheckmark: true,
        checkmarkColor: accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius * 0.7),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: BorderSide(color: accent),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius * 0.7),
          ),
        ),
      ),
    );
  }
}

/// ١ — هدوء: paper quiet. Soft sand page, one deep teal, white cards, air.
const Design calm = Design(
  id: StyleId.calm,
  nameAr: 'هدوء',
  nameEn: 'Calm',
  background: Color(0xFFF4F3EE),
  surface: Color(0xFFFFFFFF),
  ink: Color(0xFF16211F),
  muted: Color(0xFF6B7772),
  accent: Color(0xFF0F6E63),
  onAccent: Color(0xFFFFFFFF),
  accentSoft: Color(0xFFDCEBE6),
  danger: Color(0xFFB3261E),
  radius: 18,
  numberStyle: TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  ),
  bigNumberStyle: TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
  ),
  cardPadding: EdgeInsets.fromLTRB(16, 14, 16, 14),
  cardGap: 12,
  border: null,
);

/// ٢ — دفتر: the household ledger. Warm cream, terracotta, ruled rows and
/// tabular figures so amounts line up like a book.
const Design ledger = Design(
  id: StyleId.ledger,
  nameAr: 'دفتر',
  nameEn: 'Ledger',
  background: Color(0xFFFAF5E9),
  surface: Color(0xFFFFFCF4),
  ink: Color(0xFF2B2118),
  muted: Color(0xFF8A7A66),
  accent: Color(0xFFA8482A),
  onAccent: Color(0xFFFFFCF4),
  accentSoft: Color(0xFFF4E3D4),
  danger: Color(0xFF8C1D18),
  radius: 6,
  numberStyle: TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
  ),
  bigNumberStyle: TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  ),
  cardPadding: EdgeInsets.fromLTRB(14, 12, 14, 12),
  cardGap: 8,
  border: Color(0xFFE2D6BE),
);

/// ٣ — ليل: dark, for looking at it at night. Charcoal page, mint numbers,
/// amber-red only when a category is over.
const Design night = Design(
  id: StyleId.night,
  nameAr: 'ليل',
  nameEn: 'Night',
  background: Color(0xFF0F1216),
  surface: Color(0xFF1A1F26),
  ink: Color(0xFFECF2F0),
  muted: Color(0xFF8A97A3),
  accent: Color(0xFF57E0AE),
  onAccent: Color(0xFF0F1216),
  accentSoft: Color(0xFF16302A),
  danger: Color(0xFFFF8A7A),
  radius: 22,
  numberStyle: TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
  ),
  bigNumberStyle: TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.8,
  ),
  cardPadding: EdgeInsets.fromLTRB(18, 16, 18, 16),
  cardGap: 12,
  border: null,
);

Design designFor(StyleId id) => switch (id) {
  StyleId.calm => calm,
  StyleId.ledger => ledger,
  StyleId.night => night,
};

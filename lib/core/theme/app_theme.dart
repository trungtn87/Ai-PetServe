import 'package:material_ui/material_ui.dart';

/// 4/8dp spacing rhythm tokens for PetServe Z.
abstract final class PetServeSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

/// Consistent border radius tokens across Control Panel and Overlay.
abstract final class PetServeRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 22;
  static const double pill = 999;
}

/// Semantic color tokens for Light and OLED-refined Dark themes (>= 4.5:1 text contrast).
@immutable
class PetServeTokens extends ThemeExtension<PetServeTokens> {
  const PetServeTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.accentText,
    required this.onAccent,
    required this.accentSoft,
    required this.success,
    required this.successSoft,
    required this.danger,
    required this.dangerSoft,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color accentText;
  final Color onAccent;
  final Color accentSoft;
  final Color success;
  final Color successSoft;
  final Color danger;
  final Color dangerSoft;

  static const PetServeTokens light = PetServeTokens(
    canvas: Color(0xFFF6F6F8),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF1F2F5),
    border: Color(0xFFE4E4E9),
    borderStrong: Color(0xFFD2D3DC),
    textPrimary: Color(0xFF111114),
    textSecondary: Color(0xFF52525B),
    accent: Color(0xFFF59E0B),
    accentText: Color(0xFFB45309),
    onAccent: Color(0xFF111114),
    accentSoft: Color(0xFFFEF3C7),
    success: Color(0xFF059669),
    successSoft: Color(0xFFECFDF5),
    danger: Color(0xFFDC2626),
    dangerSoft: Color(0xFFFEF2F2),
  );

  static const PetServeTokens dark = PetServeTokens(
    canvas: Color(0xFF0C0C0F),
    surface: Color(0xFF16161B),
    surfaceMuted: Color(0xFF202028),
    border: Color(0xFF2B2B35),
    borderStrong: Color(0xFF3A3A47),
    textPrimary: Color(0xFFFAFAFA),
    textSecondary: Color(0xFFA1A1AA),
    accent: Color(0xFFF59E0B),
    accentText: Color(0xFFFBBF24),
    onAccent: Color(0xFF111114),
    accentSoft: Color(0xFF2B2210),
    success: Color(0xFF34D399),
    successSoft: Color(0xFF0F2920),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0xFF2C1618),
  );

  static PetServeTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<PetServeTokens>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  PetServeTokens copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? accentText,
    Color? onAccent,
    Color? accentSoft,
    Color? success,
    Color? successSoft,
    Color? danger,
    Color? dangerSoft,
  }) {
    return PetServeTokens(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
    );
  }

  @override
  PetServeTokens lerp(ThemeExtension<PetServeTokens>? other, double t) {
    if (other is! PetServeTokens) return this;
    return PetServeTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
    );
  }
}

/// Color tokens for [MiniChatPanel] in Light and Dark themes (Amber - Charcoal - White).
class MiniChatPalette {
  const MiniChatPalette({
    required this.cardBackground,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.userBubbleBg,
    required this.userBubbleText,
    required this.petBubbleBg,
    required this.petBubbleBorder,
    required this.petBubbleText,
    required this.sendButtonBg,
    required this.sendButtonIcon,
    required this.inputBg,
    required this.inputBorder,
    required this.iconButtonBg,
    required this.chipBg,
    required this.chipBorder,
    required this.chipText,
  });

  final Color cardBackground;
  final Color cardBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color userBubbleBg;
  final Color userBubbleText;
  final Color petBubbleBg;
  final Color petBubbleBorder;
  final Color petBubbleText;
  final Color sendButtonBg;
  final Color sendButtonIcon;
  final Color inputBg;
  final Color inputBorder;
  final Color iconButtonBg;
  final Color chipBg;
  final Color chipBorder;
  final Color chipText;

  static const MiniChatPalette light = MiniChatPalette(
    cardBackground: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE4E4E9),
    textPrimary: Color(0xFF111114),
    textSecondary: Color(0xFF52525B),
    userBubbleBg: Color(0xFFFDE68A),
    userBubbleText: Color(0xFF111114),
    petBubbleBg: Color(0xFFF1F2F5),
    petBubbleBorder: Color(0xFFE4E4E9),
    petBubbleText: Color(0xFF111114),
    sendButtonBg: Color(0xFFF59E0B),
    sendButtonIcon: Color(0xFFFFFFFF),
    inputBg: Color(0xFFF6F6F8),
    inputBorder: Color(0xFFE4E4E9),
    iconButtonBg: Color(0xFFF1F2F5),
    chipBg: Color(0xFFFEF3C7),
    chipBorder: Color(0xFFFDE68A),
    chipText: Color(0xFF92400E),
  );

  static const MiniChatPalette dark = MiniChatPalette(
    cardBackground: Color(0xF216161B),
    cardBorder: Color(0xFF2B2B35),
    textPrimary: Color(0xFFFAFAFA),
    textSecondary: Color(0xFFA1A1AA),
    userBubbleBg: Color(0xFFF59E0B),
    userBubbleText: Color(0xFF111114),
    petBubbleBg: Color(0xFF202028),
    petBubbleBorder: Color(0xFF3A3A47),
    petBubbleText: Color(0xFFFAFAFA),
    sendButtonBg: Color(0xFFF59E0B),
    sendButtonIcon: Color(0xFF111114),
    inputBg: Color(0xFF202028),
    inputBorder: Color(0xFF3A3A47),
    iconButtonBg: Color(0xFF202028),
    chipBg: Color(0xFF202028),
    chipBorder: Color(0xFF3A3A47),
    chipText: Color(0xFFFDE68A),
  );

  static MiniChatPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

/// Shared theme builders (bundled Vietnamese-capable font, works offline).
abstract final class AppTheme {
  static const String fontFamily = 'BeVietnamPro';
  static const Color seedColor = Color(0xFFF59E0B);

  static ThemeData light() => _buildMainTheme(Brightness.light);

  static ThemeData dark() => _buildMainTheme(Brightness.dark);

  static ThemeData main() => light();

  static ThemeData _buildMainTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final tokens = isDark ? PetServeTokens.dark : PetServeTokens.light;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );
    final scheme = baseScheme.copyWith(
      primary: tokens.accent,
      onPrimary: tokens.onAccent,
      surface: tokens.surface,
      onSurface: tokens.textPrimary,
      onSurfaceVariant: tokens.textSecondary,
      outline: tokens.border,
      outlineVariant: tokens.border,
      error: tokens.danger,
      errorContainer: tokens.dangerSoft,
      onErrorContainer: tokens.danger,
      primaryContainer: tokens.accentSoft,
      onPrimaryContainer: tokens.accentText,
    );

    return ThemeData(
      fontFamily: fontFamily,
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.canvas,
      extensions: <ThemeExtension<dynamic>>[tokens],
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: tokens.surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PetServeRadius.lg),
          side: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 13.5),
        hintStyle: TextStyle(color: tokens.textSecondary, fontSize: 13.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.borderStrong, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          foregroundColor: tokens.accentText,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 68,
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: tokens.accentSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? tokens.accentText : tokens.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? tokens.accentText : tokens.textSecondary,
          );
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: tokens.borderStrong),
          ),
        ),
      ),
    );
  }

  /// Fully transparent light theme for the overlay window.
  static ThemeData overlayLight() {
    return ThemeData(
      fontFamily: fontFamily,
      useMaterial3: true,
      canvasColor: Colors.transparent,
      scaffoldBackgroundColor: Colors.transparent,
      extensions: const <ThemeExtension<dynamic>>[PetServeTokens.light],
      colorScheme: ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: Brightness.light,
      ),
    );
  }

  /// Fully transparent dark theme for the overlay window.
  static ThemeData overlayDark() {
    return ThemeData(
      fontFamily: fontFamily,
      useMaterial3: true,
      canvasColor: Colors.transparent,
      scaffoldBackgroundColor: Colors.transparent,
      extensions: const <ThemeExtension<dynamic>>[PetServeTokens.dark],
      colorScheme: ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: Brightness.dark,
      ),
    );
  }

  static ThemeData overlay() => overlayLight();
}

import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Semantic risk, trust, neutral, and SOS tokens exposed via ThemeExtension.
@immutable
class ResqSemanticColors extends ThemeExtension<ResqSemanticColors> {
  final Color riskLow;
  final Color riskLowBg;
  final Color riskLowText;
  final Color riskMedium;
  final Color riskMediumBg;
  final Color riskMediumText;
  final Color riskHigh;
  final Color riskHighBg;
  final Color riskHighText;
  final Color info;
  final Color infoBg;
  final Color infoText;
  final Color headerBg;
  final Color onHeader;
  final Color onHeaderMuted;
  final Color headerActionBg;
  final Color headerActionBorder;
  final Color sos;
  final Color onSos;
  final Color scrim;
  final Color transparent;

  const ResqSemanticColors({
    required this.riskLow,
    required this.riskLowBg,
    required this.riskLowText,
    required this.riskMedium,
    required this.riskMediumBg,
    required this.riskMediumText,
    required this.riskHigh,
    required this.riskHighBg,
    required this.riskHighText,
    required this.info,
    required this.infoBg,
    required this.infoText,
    required this.headerBg,
    required this.onHeader,
    required this.onHeaderMuted,
    required this.headerActionBg,
    required this.headerActionBorder,
    required this.sos,
    required this.onSos,
    required this.scrim,
    required this.transparent,
  });

  static const light = ResqSemanticColors(
    riskLow: AppColors.success,
    riskLowBg: AppColors.successBg,
    riskLowText: AppColors.successText,
    riskMedium: AppColors.warning,
    riskMediumBg: AppColors.warningBg,
    riskMediumText: AppColors.warningText,
    riskHigh: AppColors.error,
    riskHighBg: AppColors.errorContainer,
    riskHighText: AppColors.onErrorContainer,
    info: AppColors.info,
    infoBg: AppColors.infoBg,
    infoText: AppColors.infoText,
    headerBg: AppColors.headerBg,
    onHeader: AppColors.onHeader,
    onHeaderMuted: AppColors.onHeaderMuted,
    headerActionBg: AppColors.headerActionBg,
    headerActionBorder: AppColors.headerActionBorder,
    sos: AppColors.sosRed,
    onSos: AppColors.white,
    scrim: AppColors.scrim,
    transparent: AppColors.transparent,
  );

  static const dark = ResqSemanticColors(
    riskLow: AppColors.darkSuccess,
    riskLowBg: AppColors.darkSuccessBg,
    riskLowText: AppColors.darkSuccessText,
    riskMedium: AppColors.darkWarning,
    riskMediumBg: AppColors.darkWarningBg,
    riskMediumText: AppColors.darkWarningText,
    riskHigh: AppColors.darkError,
    riskHighBg: AppColors.darkErrorContainer,
    riskHighText: AppColors.darkOnErrorContainer,
    info: AppColors.darkInfo,
    infoBg: AppColors.darkInfoBg,
    infoText: AppColors.darkInfoText,
    headerBg: AppColors.darkHeaderBg,
    onHeader: AppColors.darkOnHeader,
    onHeaderMuted: AppColors.darkOnHeaderMuted,
    headerActionBg: AppColors.darkHeaderActionBg,
    headerActionBorder: AppColors.darkHeaderActionBorder,
    sos: AppColors.darkSosRed,
    onSos: AppColors.white,
    scrim: AppColors.scrim,
    transparent: AppColors.transparent,
  );

  @override
  ResqSemanticColors copyWith({
    Color? riskLow,
    Color? riskLowBg,
    Color? riskLowText,
    Color? riskMedium,
    Color? riskMediumBg,
    Color? riskMediumText,
    Color? riskHigh,
    Color? riskHighBg,
    Color? riskHighText,
    Color? info,
    Color? infoBg,
    Color? infoText,
    Color? headerBg,
    Color? onHeader,
    Color? onHeaderMuted,
    Color? headerActionBg,
    Color? headerActionBorder,
    Color? sos,
    Color? onSos,
    Color? scrim,
    Color? transparent,
  }) {
    return ResqSemanticColors(
      riskLow: riskLow ?? this.riskLow,
      riskLowBg: riskLowBg ?? this.riskLowBg,
      riskLowText: riskLowText ?? this.riskLowText,
      riskMedium: riskMedium ?? this.riskMedium,
      riskMediumBg: riskMediumBg ?? this.riskMediumBg,
      riskMediumText: riskMediumText ?? this.riskMediumText,
      riskHigh: riskHigh ?? this.riskHigh,
      riskHighBg: riskHighBg ?? this.riskHighBg,
      riskHighText: riskHighText ?? this.riskHighText,
      info: info ?? this.info,
      infoBg: infoBg ?? this.infoBg,
      infoText: infoText ?? this.infoText,
      headerBg: headerBg ?? this.headerBg,
      onHeader: onHeader ?? this.onHeader,
      onHeaderMuted: onHeaderMuted ?? this.onHeaderMuted,
      headerActionBg: headerActionBg ?? this.headerActionBg,
      headerActionBorder: headerActionBorder ?? this.headerActionBorder,
      sos: sos ?? this.sos,
      onSos: onSos ?? this.onSos,
      scrim: scrim ?? this.scrim,
      transparent: transparent ?? this.transparent,
    );
  }

  @override
  ResqSemanticColors lerp(ThemeExtension<ResqSemanticColors>? other, double t) {
    if (other is! ResqSemanticColors) return this;
    return ResqSemanticColors(
      riskLow: Color.lerp(riskLow, other.riskLow, t)!,
      riskLowBg: Color.lerp(riskLowBg, other.riskLowBg, t)!,
      riskLowText: Color.lerp(riskLowText, other.riskLowText, t)!,
      riskMedium: Color.lerp(riskMedium, other.riskMedium, t)!,
      riskMediumBg: Color.lerp(riskMediumBg, other.riskMediumBg, t)!,
      riskMediumText: Color.lerp(riskMediumText, other.riskMediumText, t)!,
      riskHigh: Color.lerp(riskHigh, other.riskHigh, t)!,
      riskHighBg: Color.lerp(riskHighBg, other.riskHighBg, t)!,
      riskHighText: Color.lerp(riskHighText, other.riskHighText, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoBg: Color.lerp(infoBg, other.infoBg, t)!,
      infoText: Color.lerp(infoText, other.infoText, t)!,
      headerBg: Color.lerp(headerBg, other.headerBg, t)!,
      onHeader: Color.lerp(onHeader, other.onHeader, t)!,
      onHeaderMuted: Color.lerp(onHeaderMuted, other.onHeaderMuted, t)!,
      headerActionBg: Color.lerp(headerActionBg, other.headerActionBg, t)!,
      headerActionBorder: Color.lerp(headerActionBorder, other.headerActionBorder, t)!,
      sos: Color.lerp(sos, other.sos, t)!,
      onSos: Color.lerp(onSos, other.onSos, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      transparent: Color.lerp(transparent, other.transparent, t)!,
    );
  }
}

/// Standardized spacing (4/8/12/16/24/32) and radius (12/16/28/pill) scale.
class AppTokens {
  AppTokens._();

  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 28;
  static const double radiusPill = 999;

  static const BorderRadius borderRadiusSm = BorderRadius.all(Radius.circular(radiusSm));
  static const BorderRadius borderRadiusMd = BorderRadius.all(Radius.circular(radiusMd));
  static const BorderRadius borderRadiusLg = BorderRadius.all(Radius.circular(radiusLg));
  static const BorderRadius borderRadiusPill = BorderRadius.all(Radius.circular(radiusPill));

  static const RoundedRectangleBorder shapeSm = RoundedRectangleBorder(borderRadius: borderRadiusSm);
  static const RoundedRectangleBorder shapeMd = RoundedRectangleBorder(borderRadius: borderRadiusMd);
  static const RoundedRectangleBorder shapeLg = RoundedRectangleBorder(borderRadius: borderRadiusLg);

  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s24 = 24;
  static const double s32 = 32;

  static const double minTouchTarget = 48;
  static const double maxContentWidth = 600;
  static const double railBreakpoint = 840;
  static const double tabletBreakpoint = 600;
}

class AppTheme {
  AppTheme._();

  static TextTheme _buildTextTheme(Color primaryText, Color secondaryText) {
    const fallback = ['Noto Sans Malayalam', 'Roboto', 'sans-serif'];
    const tabular = [FontFeature.tabularFigures()];
    return TextTheme(
      displaySmall: TextStyle(color: primaryText, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.2, fontFamilyFallback: fallback),
      headlineMedium: TextStyle(color: primaryText, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.25, fontFamilyFallback: fallback),
      headlineSmall: TextStyle(color: primaryText, fontSize: 20, fontWeight: FontWeight.w700, height: 1.28, fontFamilyFallback: fallback),
      titleLarge: TextStyle(color: primaryText, fontSize: 18, fontWeight: FontWeight.w700, height: 1.32, fontFamilyFallback: fallback),
      titleMedium: TextStyle(color: primaryText, fontSize: 16, fontWeight: FontWeight.w600, height: 1.35, fontFamilyFallback: fallback),
      titleSmall: TextStyle(color: primaryText, fontSize: 14, fontWeight: FontWeight.w600, height: 1.35, fontFamilyFallback: fallback, fontFeatures: tabular),
      bodyLarge: TextStyle(color: primaryText, fontSize: 16, fontWeight: FontWeight.w400, height: 1.48, fontFamilyFallback: fallback),
      bodyMedium: TextStyle(color: secondaryText, fontSize: 14, fontWeight: FontWeight.w400, height: 1.48, fontFamilyFallback: fallback),
      bodySmall: TextStyle(color: secondaryText, fontSize: 12, fontWeight: FontWeight.w500, height: 1.38, fontFamilyFallback: fallback, fontFeatures: tabular),
      labelLarge: TextStyle(color: primaryText, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.2, fontFamilyFallback: fallback, fontFeatures: tabular),
      labelMedium: TextStyle(color: secondaryText, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.3, fontFamilyFallback: fallback, fontFeatures: tabular),
      labelSmall: TextStyle(color: secondaryText, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.35, fontFamilyFallback: fallback, fontFeatures: tabular),
    );
  }

  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.white,
      primaryContainer: AppColors.chipSelectedBg,
      onPrimaryContainer: AppColors.backwaterTealDarkText,
      secondary: AppColors.secondary,
      onSecondary: AppColors.white,
      secondaryContainer: AppColors.surfaceVariant,
      onSecondaryContainer: AppColors.textPrimary,
      tertiary: AppColors.tertiary,
      onTertiary: AppColors.white,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.surfaceContainerLow,
      surfaceContainer: AppColors.background,
      surfaceContainerHigh: AppColors.surfaceVariant,
      error: AppColors.error,
      onError: AppColors.white,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,
      outline: AppColors.border,
      outlineVariant: AppColors.divider,
      shadow: AppColors.shadow,
    );

    return _buildTheme(colorScheme, Brightness.light, ResqSemanticColors.light);
  }

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.darkPrimary,
      onPrimary: Color(0xFF0A2927),
      primaryContainer: AppColors.darkChipSelectedBg,
      onPrimaryContainer: AppColors.darkInfoText,
      secondary: AppColors.darkSecondary,
      onSecondary: Color(0xFF0A2910),
      secondaryContainer: AppColors.darkSurfaceVariant,
      onSecondaryContainer: AppColors.darkTextPrimary,
      tertiary: AppColors.darkTertiary,
      onTertiary: AppColors.black,
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkTextPrimary,
      onSurfaceVariant: AppColors.darkTextSecondary,
      surfaceContainerLowest: AppColors.darkBackground,
      surfaceContainerLow: AppColors.darkCardBg,
      surfaceContainer: AppColors.darkSurface,
      surfaceContainerHigh: AppColors.darkSurfaceVariant,
      error: AppColors.darkError,
      onError: Color(0xFF330B0B),
      errorContainer: AppColors.darkErrorContainer,
      onErrorContainer: AppColors.darkOnErrorContainer,
      outline: AppColors.darkBorder,
      outlineVariant: AppColors.darkDivider,
      shadow: AppColors.darkShadow,
    );

    return _buildTheme(colorScheme, Brightness.dark, ResqSemanticColors.dark);
  }

  static ThemeData _buildTheme(
    ColorScheme cs,
    Brightness brightness,
    ResqSemanticColors semantic,
  ) {
    final textTheme = _buildTextTheme(cs.onSurface, cs.onSurfaceVariant);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'sans-serif',
      colorScheme: cs,
      primaryColor: cs.primary,
      scaffoldBackgroundColor: brightness == Brightness.light ? AppColors.background : AppColors.darkBackground,
      cardColor: cs.surfaceContainerLow,
      dividerColor: cs.outlineVariant,
      textTheme: textTheme,
      extensions: [semantic],

      appBarTheme: AppBarTheme(
        backgroundColor: brightness == Brightness.light ? AppColors.background : AppColors.darkBackground,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: cs.secondary,
        centerTitle: false,
        iconTheme: IconThemeData(color: cs.primary),
        titleTextStyle: textTheme.titleLarge,
      ),

      cardTheme: CardThemeData(
        color: cs.surfaceContainerLow,
        elevation: 0,
        surfaceTintColor: AppColors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surface,
        indicatorColor: cs.primaryContainer,
        elevation: 1,
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium!.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? cs.primary : cs.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? cs.primary : cs.onSurfaceVariant,
          );
        }),
      ),

      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cs.surface,
        indicatorColor: cs.primaryContainer,
        selectedIconTheme: IconThemeData(color: cs.primary),
        unselectedIconTheme: IconThemeData(color: cs.onSurfaceVariant),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainerLow,
        selectedColor: cs.primaryContainer,
        side: BorderSide(color: cs.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusPill)),
        labelStyle: textTheme.labelMedium?.copyWith(color: cs.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.s12, vertical: AppTokens.s8),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          selectedBackgroundColor: cs.primaryContainer,
          selectedForegroundColor: cs.onPrimaryContainer,
          foregroundColor: cs.onSurfaceVariant,
          side: BorderSide(color: cs.outline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusSm)),
        ),
      ),

      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerLow),
        side: WidgetStatePropertyAll(BorderSide(color: cs.outline)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusMd)),
        ),
        constraints: const BoxConstraints(minHeight: AppTokens.minTouchTarget),
        hintStyle: WidgetStatePropertyAll(textTheme.bodyMedium),
        textStyle: WidgetStatePropertyAll(textTheme.bodyLarge),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: cs.surface,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusLg)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surface,
        modalBackgroundColor: cs.surface,
        showDragHandle: true,
        elevation: 4,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppTokens.radiusLg)),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppTokens.s16, vertical: AppTokens.s12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: cs.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: cs.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          borderSide: BorderSide(color: cs.error),
        ),
        hintStyle: textTheme.bodyMedium,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          elevation: 0,
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusSm)),
          padding: const EdgeInsets.symmetric(vertical: AppTokens.s12, horizontal: AppTokens.s16),
          textStyle: textTheme.labelLarge,
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusSm)),
          padding: const EdgeInsets.symmetric(vertical: AppTokens.s12, horizontal: AppTokens.s16),
          textStyle: textTheme.labelLarge,
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.primary,
          side: BorderSide(color: cs.outline),
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTokens.radiusSm)),
          padding: const EdgeInsets.symmetric(vertical: AppTokens.s12, horizontal: AppTokens.s16),
          textStyle: textTheme.labelLarge,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cs.primary,
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: textTheme.labelLarge,
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: semantic.sos,
        foregroundColor: semantic.onSos,
        elevation: 3,
      ),

      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),

      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: cs.primary,
        collapsedIconColor: cs.onSurfaceVariant,
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: semantic.headerBg,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: semantic.onHeader),
        shape: AppTokens.shapeSm,
      ),
    );
  }
}

/// Visual stamp tokens used when burning offline geo-tags onto camera photos.
@immutable
class GeoTagStampStyle {
  final Color panelColor;
  final Color borderColor;
  final Color badgeColor;
  final Color badgeTextColor;
  final Color primaryTextColor;
  final Color secondaryTextColor;
  final TextStyle badgeStyle;
  final TextStyle titleStyle;
  final TextStyle detailStyle;

  const GeoTagStampStyle({
    required this.panelColor,
    required this.borderColor,
    required this.badgeColor,
    required this.badgeTextColor,
    required this.primaryTextColor,
    required this.secondaryTextColor,
    required this.badgeStyle,
    required this.titleStyle,
    required this.detailStyle,
  });

  factory GeoTagStampStyle.defaults({required bool gpsVerified}) {
    final badgeBg = gpsVerified ? AppColors.success : AppColors.warning;
    const panel = Color(0xCC0D1B1A);
    const whiteText = AppColors.darkTextPrimary;
    const mutedText = Color(0xFFD6E4E2);
    return GeoTagStampStyle(
      panelColor: panel,
      borderColor: AppColors.backwaterTealSoft,
      badgeColor: badgeBg,
      badgeTextColor: AppColors.darkTextPrimary,
      primaryTextColor: whiteText,
      secondaryTextColor: mutedText,
      badgeStyle: const TextStyle(
        color: AppColors.darkTextPrimary,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
      titleStyle: const TextStyle(
        color: whiteText,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
      detailStyle: const TextStyle(
        color: mutedText,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

/// Convenience getter for semantic risk & SOS colors from BuildContext.
extension ResqThemeContext on BuildContext {
  ResqSemanticColors get resqColors =>
      Theme.of(this).extension<ResqSemanticColors>() ?? ResqSemanticColors.light;
}

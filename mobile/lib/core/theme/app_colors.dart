import 'package:flutter/material.dart';

/// Kerala Backwaters palette (deep teal primary, leaf green safe, warm sand bg, amber/red risk) — WCAG AA verified.
class AppColors {
  AppColors._();

  // --- Utility Neutrals (keeps Widgets free of Colors.* / Color(0x...)) ---
  static const Color transparent = Color(0x00000000);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color scrim = Color(0x8C000000);

  // --- Brand Tokens (Backwaters: Deep Teal, Leaf Green, Warm Sand) ---
  static const Color backwaterTeal = Color(0xFF0F5C61); // 6.74:1 on sand, 7.71:1 on white
  static const Color backwaterTealSoft = Color(0xFFD6ECEB);
  static const Color backwaterTealDarkText = Color(0xFF08383B);
  static const Color leafGreen = Color(0xFF2E7D32);
  static const Color warmSandBg = Color(0xFFF5EFE6);

  // --- Light Theme Colors ---
  static const Color primary = backwaterTeal;
  static const Color secondary = leafGreen;
  static const Color tertiary = Color(0xFF6B5B4B); // wet earth accent
  static const Color background = warmSandBg;
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEBE3D7);
  static const Color cardBg = Color(0xFFFFFFFF);

  // Header Band (Distinct Deep Backwater Teal top bar with white typography)
  static const Color headerBg = backwaterTeal;
  static const Color onHeader = white;
  static const Color onHeaderMuted = backwaterTealSoft;
  static const Color headerActionBg = Color(0x26FFFFFF);
  static const Color headerActionBorder = Color(0x3DFFFFFF);
  static const Color textPrimary = Color(0xFF182423); // 13.97:1 on sand
  static const Color textSecondary = Color(0xFF4A5957); // 6.43:1 on sand
  static const Color border = Color(0xFFDCD3C6);
  static const Color divider = Color(0xFFD2C8B9);

  // Status & Risk (Light Mode - WCAG AA >= 4.5:1)
  static const Color error = Color(0xFFC62828);
  static const Color sosRed = Color(0xFFC62828); // 5.62:1 w/ white
  static const Color errorContainer = Color(0xFFFEE2E2);
  static const Color onErrorContainer = Color(0xFF7F1D1D); // 8.20:1 on errorContainer

  static const Color warning = Color(0xFFB45309);
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color warningText = Color(0xFF78350F); // 8.15:1 on warningBg

  static const Color success = Color(0xFF15803D);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF14532D); // 8.30:1 on successBg

  static const Color info = backwaterTeal;
  static const Color infoBg = backwaterTealSoft;
  static const Color infoText = backwaterTealDarkText; // 10.41:1 on infoBg

  static const Color navBarBg = Color(0xFFFFFFFF);
  static const Color chipSelectedBg = backwaterTealSoft;
  static const Color shadow = Color(0x1A182423);
  static const Color darkShadow = Color(0x4D000000);

  // --- Dark Theme Colors (Night Backwater Slate) ---
  static const Color darkPrimary = Color(0xFF5EC2B7); // 7.39:1 on darkCardBg
  static const Color darkSecondary = Color(0xFF6BCB77);
  static const Color darkTertiary = Color(0xFFA89F91);
  static const Color darkBackground = Color(0xFF111817); // 16.39:1 w/ darkTextPrimary
  static const Color darkSurface = Color(0xFF17201F);
  static const Color darkCardBg = Color(0xFF1B2524);
  static const Color darkSurfaceVariant = Color(0xFF253331);
  static const Color darkTextPrimary = Color(0xFFF2F5F3);
  static const Color darkTextSecondary = Color(0xFFB4C2BF); // 8.54:1 on darkCardBg
  static const Color darkBorder = Color(0xFF2E3D3B);
  static const Color darkDivider = Color(0xFF283634);

  // Status & Risk (Dark Mode - WCAG AA >= 4.5:1)
  static const Color darkError = Color(0xFFF87171);
  static const Color darkSosRed = Color(0xFFDC2626); // 4.83:1 w/ white
  static const Color darkErrorContainer = Color(0xFF451414);
  static const Color darkOnErrorContainer = Color(0xFFFECACA); // 10.65:1

  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color darkWarningBg = Color(0xFF3B2808);
  static const Color darkWarningText = Color(0xFFFDE68A); // 11.29:1

  static const Color darkSuccess = Color(0xFF4ADE80);
  static const Color darkSuccessBg = Color(0xFF133320);
  static const Color darkSuccessText = Color(0xFFBBF7D0); // 11.38:1

  static const Color darkInfo = Color(0xFF5EC2B7);
  static const Color darkInfoBg = Color(0xFF193E3C);
  static const Color darkInfoText = Color(0xFFCBECE9); // 9.31:1

  static const Color darkNavBarBg = Color(0xFF17201F);
  static const Color darkChipSelectedBg = Color(0xFF193E3C);
  static const Color darkHeaderBg = Color(0xFF0A393D);
  static const Color darkOnHeader = darkTextPrimary;
  static const Color darkOnHeaderMuted = Color(0xFFA7D3CF);
  static const Color darkHeaderActionBg = Color(0x21F2F5F3);
  static const Color darkHeaderActionBorder = Color(0x33F2F5F3);

  // --- Context Helpers ---
  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
  static Color getPrimary(BuildContext context) => Theme.of(context).colorScheme.primary;
  static Color getOnPrimary(BuildContext context) => Theme.of(context).colorScheme.onPrimary;
  static Color getBackground(BuildContext context) => Theme.of(context).scaffoldBackgroundColor;
  static Color getSurface(BuildContext context) => Theme.of(context).colorScheme.surface;
  static Color getCardBg(BuildContext context) => Theme.of(context).colorScheme.surfaceContainerLow;
  static Color getCardBackground(BuildContext context) => Theme.of(context).colorScheme.surfaceContainerLow;
  static Color getTextPrimary(BuildContext context) => Theme.of(context).colorScheme.onSurface;
  static Color getTextSecondary(BuildContext context) => Theme.of(context).colorScheme.onSurfaceVariant;
  static Color getBorder(BuildContext context) => Theme.of(context).colorScheme.outline;
  static Color getDivider(BuildContext context) => Theme.of(context).colorScheme.outlineVariant;
  static Color getError(BuildContext context) => Theme.of(context).colorScheme.error;
  static Color getOnError(BuildContext context) => Theme.of(context).colorScheme.onError;
  static Color getWarning(BuildContext context) => isDark(context) ? darkWarning : warning;
  static Color getWarningBg(BuildContext context) => isDark(context) ? darkWarningBg : warningBg;
  static Color getWarningText(BuildContext context) => isDark(context) ? darkWarningText : warningText;
  static Color getSuccess(BuildContext context) => isDark(context) ? darkSuccess : success;
  static Color getSuccessBg(BuildContext context) => isDark(context) ? darkSuccessBg : successBg;
  static Color getSuccessText(BuildContext context) => isDark(context) ? darkSuccessText : successText;
  static Color getInfo(BuildContext context) => isDark(context) ? darkInfo : info;
  static Color getInfoBg(BuildContext context) => isDark(context) ? darkInfoBg : infoBg;
  static Color getInfoText(BuildContext context) => isDark(context) ? darkInfoText : infoText;
}

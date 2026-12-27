import 'package:material_ui/material_ui.dart';

/// Unified color and shape tokens for the 90s analog metal-chassis UI.
/// All text colors are verified >= 4.5:1 WCAG AA against every dark surface.
abstract final class CameraThemeTokens {
  // Neutral dark chassis surfaces
  static const Color bgDeep = Color(0xFF131210);
  static const Color bgVoid = Color(0xFF0E0D0C);
  static const Color surface = Color(0xFF1A1916);
  static const Color panel = Color(0xFF141311);
  static const Color card = Color(0xFF161513);
  static const Color cardSelected = Color(0xFF262420);
  static const Color controlBg = Color(0xFF1C1B18);
  static const Color border = Color(0xFF34312C);
  static const Color borderSubtle = Color(0xFF2F2C27);

  // High-contrast warm neutrals (verified with antislop contrast-check.py)
  static const Color textPrimary = Color(0xFFF3EFE6);
  static const Color textSecondary = Color(0xFFC2BCB1);
  static const Color textMuted = Color(0xFFA6A096); // 5.57:1–7.48:1 on dark surfaces

  // Single focal accent + functional status colors
  static const Color accent = Color(0xFFE09F3E);
  static const Color lcdBg = Color(0xFF181F19);
  static const Color lcdPrimary = Color(0xFFB5E48C);
  static const Color lcdSecondary = Color(0xFF84B86A);
  static const Color dateOrange = Color(0xFFFF8833);
  static const Color recordRed = Color(0xFFD93829);
  static const Color dangerText = Color(0xFFFF5A4E);
  static const Color successGreen = Color(0xFF56D48D);

  // Radius scale (R-11)
  static const double rSmall = 4.0;
  static const double rControl = 8.0;
  static const double rPanel = 10.0;
  static const double rPill = 20.0;
}

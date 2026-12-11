import 'package:flutter/material.dart';

abstract final class AppColors {
  static const burgundy = Color(0xff8a0f1e);
  static const burgundyDark = Color(0xff570913);
  static const burgundyLight = Color(0xfffdf2f3);
  static const ink = Color(0xff1a1719);
  static const paper = Color(0xfff3f1f0);
  static const muted = Color(0xff5f585b);
  static const border = Color(0xffcbc3c0);
  static const fieldBorder = Color(0xffcbc3c0);

  // Status colors matching Figma
  static const statusInProgressBg = Color(0xfffff7ed);
  static const statusInProgressText = Color(0xffc2410c);

  static const statusPendingBg = Color(0xffeff6ff);
  static const statusPendingText = Color(0xff1d4ed8);

  static const statusCompletedBg = Color(0xffecfdf5);
  static const statusCompletedText = Color(0xff059669);

  static const success = Color(0xff10b981);
  static const warning = Color(0xfff59e0b);
  static const danger = Color(0xffef4444);

  static const warningBg = Color(0xfffef3c7);
  static const warningText = Color(0xffb45309);
  static const neutralBg = Color(0xfff1f5f9);
  static const navIndicator = Color(0xffffe8e9);

  // 2026 Palette Tokens
  static const background = Color(0xfff3f1f0);
  static const inkWarm = Color(0xff1a1719);
  static const mutedWarm = Color(0xff5f585b);
  static const softBurgundy = Color(0xfff9e3e5);

  static const successBg = Color(0xffecfdf5);
  static const successText = Color(0xff047857);
  static const warningStrongText = Color(0xffb45309);
  static const info = Color(0xff2563eb);
  static const infoBg = Color(0xffeff6ff);
  static const infoText = Color(0xff1d4ed8);
  static const dangerBg = Color(0xfffee2e2);
  static const dangerText = Color(0xffb91c1c);

  // Figma Redesign Tokens
  static const cream = Color(0xfffaf5ef);
  static const inputFill = Color(0xfff4f1ee);
  static const burgundyInputFill = Color(0xff6e0b16);
  static const amberOrb = Color(0xfff5a623);

  // Dark Mode Tokens
  static const darkBackground = Color(0xff121011);
  static const darkCard = Color(0xff1e1a1c);
  static const darkField = Color(0xff262124);
  static const darkBorder = Color(0xff433b3f);
  static const darkInk = Color(0xfff5f1f2);
  static const darkMuted = Color(0xffb8afb3);
  static const darkMaroonAccent = Color(0xffff8a94);
  static const darkSoftBurgundy = Color(0xff3a171c);
  static const darkCream = Color(0xff251f21);
  static const darkSuccessBg = Color(0xff122921);
  static const darkSuccessText = Color(0xff6ee7b7);
  static const darkWarningBg = Color(0xff2e2211);
  static const darkWarningText = Color(0xfffcd34d);
  static const darkInfoBg = Color(0xff16233b);
  static const darkInfoText = Color(0xff93c5fd);
  static const darkDangerBg = Color(0xff331619);
  static const darkDangerText = Color(0xfffca5a5);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color ofBackground(BuildContext context) =>
      isDark(context) ? darkBackground : background;

  static Color ofCard(BuildContext context) =>
      isDark(context) ? darkCard : Colors.white;

  static Color ofField(BuildContext context) =>
      isDark(context) ? darkField : Colors.white;

  static Color ofBorder(BuildContext context) =>
      isDark(context) ? darkBorder : fieldBorder;

  static Color ofInk(BuildContext context) =>
      isDark(context) ? darkInk : inkWarm;

  static Color ofMuted(BuildContext context) =>
      isDark(context) ? darkMuted : mutedWarm;

  static Color ofMaroonAccent(BuildContext context) =>
      isDark(context) ? darkMaroonAccent : burgundy;

  static Color ofSoftBurgundy(BuildContext context) =>
      isDark(context) ? darkSoftBurgundy : softBurgundy;

  static Color ofCream(BuildContext context) =>
      isDark(context) ? darkCream : cream;
}

abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const cardPad = 14.0;
  static const lg = 16.0;
  static const pagePad = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
}

abstract final class AppRadius {
  static const r12 = 12.0;
  static const r16 = 16.0;
  static const r20 = 20.0;
  static const r24 = 24.0;
  static const r28 = 28.0;
  static const pill = 999.0;
}

abstract final class AppShadows {
  static const List<BoxShadow> softCard = [
    BoxShadow(
      color: Color(0x0d17141a), // ~5% opacity
      blurRadius: 12,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> fabGlow = [
    BoxShadow(
      color: Color(0x4d8b0d1b), // ~30% burgundy glow
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];
}

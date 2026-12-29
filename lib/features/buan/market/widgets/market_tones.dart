import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Pazarın canlı moru (M2 tasarımı, 29 Ara 2026): BU'AN morunun daha açık ve canlı tonu. İki temada da aynı; üstünde
/// beyaz ve [marketPurpleSoft] metin ≥ 4,5:1. Koyu gece bandı ve açık mor bant beğenilmedi, geri getirilmez.
const marketPurple = Color(0xFF93389C);

/// Mor bant üstündeki hapların zemini.
const marketPurpleDeep = Color(0xFF7A2C83);

/// Mor bant ve hapların üstündeki ikincil metin.
const marketPurpleSoft = Color(0xFFF6E6F7);

/// Kart ve sayfa zemininde mor vurgu (halka, ilerleme çubuğu, "Hedefin"): açık temada canlı mor, koyu temada okunan açık mor.
Color marketAccent(AppPalette p) => p.isDark ? p.purT : marketPurple;

import 'package:flutter/painting.dart';

/// Sitedeki hero zemini (`tokens.css` `--hero-1…4`): 135° geçiş ve vurgu rengi (etiket noktası, hale, yıldızlar).
typedef HeroTone = ({List<Color> colors, List<double> stops, Color accent});

const _heroes = <String, HeroTone>{
  // Kulüp: gençlik merkezleri ve fırsatlar.
  'opportunity': (
    colors: [Color(0xFF2BB3C0), Color(0xFF57C08A), Color(0xFF8CC63F)],
    stops: [0, .52, 1],
    accent: Color(0xFF3FE0DA),
  ),
  // Havuz: havuzlar, kurslar.
  'event': (
    colors: [Color(0xFF0F6E8C), Color(0xFF1F9BB5), Color(0xFF4FD4E0)],
    stops: [0, .46, 1],
    accent: Color(0xFF8DF0FF),
  ),
  // Spor: spor okulları ve tesisleri.
  'spin': (
    colors: [Color(0xFF3D6B1F), Color(0xFF6EA52F), Color(0xFFA8D24A)],
    stops: [0, .48, 1],
    accent: Color(0xFFDCF96F),
  ),
  'buan': (
    colors: [Color(0xFF4A0850), Color(0xFF7D1B86), Color(0xFFC45AA0)],
    stops: [0, .46, 1],
    accent: Color(0xFFFFB3E6),
  ),
};

HeroTone heroToneOf(String tone) => _heroes[tone] ?? _heroes['buan']!;

/// Slaytın `ton` değeri (1–4) → zemin; sıra sitedeki `--c-hero-1…4` ile aynı.
HeroTone heroToneAt(int tone) => heroToneOf(const ['opportunity', 'event', 'spin', 'buan'][(tone - 1).clamp(0, 3)]);

/// Metin okunsun diye zeminin üstündeki koyu örtü (sitede `rgba(8,6,20,.45)`).
const heroScrim = Color(0x73080614);

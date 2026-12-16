import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../core/widgets/widgets.dart';

/// Keşfet kısayollarının renkli çizimleri ve açık renkli karoları. Haritadaki kategori çizimleriyle ([CategoryArt]) aynı
/// dil: koyu kontur, düz renk, küçük parıltılar. Renkler temadan bağımsızdır (çıkartma gibi). Anahtar, kısayolun `icon`
/// alanıdır; burada olmayan anahtar eski çizgi ikonla çizilir (bkz. `HomeShortcuts`).
abstract final class HomeShortcutArt {
  /// Çizimin karodaki boyu ([HomeShortcutTile.size] 64 iken).
  static const artRatio = 42 / 64;

  static String? of(String key) => _svgs[key];

  static Iterable<String> get keys => _svgs.keys;

  /// Karonun açık zemini.
  static Color tileColor(String key) => _tiles[key] ?? const Color(0xFFE1F4F6);

  static const _tiles = <String, Color>{
    'map': Color(0xFFE1F4F6),
    'calendar': Color(0xFFFBE9F1),
    'pool': Color(0xFFDCEFFA),
    'ball': Color(0xFFEAF5DC),
    'tennis': Color(0xFFFBE8DC),
    'building': Color(0xFFFEF3DB),
    'game': Color(0xFFECE3F8),
    'poll': Color(0xFFE3F5EC),
  };

  static final _svgs = <String, String>{
    /// Harita: katlanmış harita, kesik çizgili yol ve pembe iğne.
    'map': '<svg viewBox="0 0 48 48">'
        '<path d="M5 13 17 8l14 5 12-5v27l-12 5-14-5-12 5z" fill="#A8E6CF" stroke="#14121F" stroke-width="1.8" '
        'stroke-linejoin="round"/>'
        '<path d="M17 8l14 5v27l-14-5z" fill="#E2F1CF" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
        '<path d="M9 34c3-5 7-3 10-6s5-6 9-6" fill="none" stroke="#1D7881" stroke-width="2" stroke-dasharray="2.4 2.6" '
        'stroke-linecap="round"/>'
        '<path d="M32 31c-5.4-6-7.8-9.4-7.8-13a7.8 7.8 0 0 1 15.6 0c0 3.6-2.4 7-7.8 13z" fill="#E0609A" stroke="#14121F" '
        'stroke-width="1.8" stroke-linejoin="round"/>'
        '<circle cx="32" cy="17.8" r="2.9" fill="#FFFFFF" stroke="#14121F" stroke-width="1.4"/></svg>',

    /// Etkinlikler: kırmızı başlıklı takvim yaprağı ve sarı yıldız.
    'calendar': '<svg viewBox="0 0 48 48">'
        '<rect x="5" y="10" width="32" height="30" rx="4" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8"/>'
        '<path d="M5 14a4 4 0 0 1 4-4h24a4 4 0 0 1 4 4v5H5z" fill="#E5484D" stroke="#14121F" stroke-width="1.8" '
        'stroke-linejoin="round"/>'
        '<rect x="11" y="6" width="3.4" height="8" rx="1.7" fill="#14121F"/>'
        '<rect x="27.6" y="6" width="3.4" height="8" rx="1.7" fill="#14121F"/>'
        '<path d="M10 24h4v4h-4zM17 24h4v4h-4zM24 24h4v4h-4zM10 31h4v4h-4zM17 31h4v4h-4z" fill="#C9C7D2"/>'
        '<path d="M38 25.5l2.3 4.7 5.2.8-3.8 3.6.9 5.1-4.6-2.4-4.6 2.4.9-5.1-3.8-3.6 5.2-.8z" fill="#F5C400" '
        'stroke="#14121F" stroke-width="1.6" stroke-linejoin="round"/></svg>',

    /// Havuzlar: suya yarı batmış pembe-beyaz can simidi.
    'pool': '<svg viewBox="0 0 48 48">'
        '<circle cx="24" cy="21" r="13" fill="#E0609A"/>'
        '<path d="M24 8.9v5.7M24 27.4v5.7M11.9 21h5.7M30.4 21h5.7" stroke="#FFFFFF" stroke-width="5"/>'
        '<circle cx="24" cy="21" r="13" fill="none" stroke="#14121F" stroke-width="1.8"/>'
        '<circle cx="24" cy="21" r="6.4" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8"/>'
        '<path d="M2 32.5c3.7 0 3.7-2.4 7.3-2.4s3.7 2.4 7.3 2.4 3.7-2.4 7.4-2.4 3.7 2.4 7.3 2.4 3.7-2.4 7.3-2.4 3.7 2.4 '
        '7.4 2.4V43a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3z" fill="#2BB3C0" stroke="#14121F" stroke-width="1.8" '
        'stroke-linejoin="round"/>'
        '<path d="M8 38.5h7M27 40.5h9" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-opacity=".75"/>'
        '</svg>',

    /// Spor okulları: kep giymiş futbol topu.
    'ball': '<svg viewBox="0 0 48 48">'
        '<circle cx="24" cy="29" r="14" fill="#FFFFFF" stroke="#14121F" stroke-width="1.8"/>'
        '<path d="M24 23.8l4.95 3.59-1.89 5.82h-6.12l-1.89-5.82z" fill="#14121F"/>'
        '<path d="M24 23.8v-7.3M28.95 27.39l6.94-2.25M27.06 33.21l4.29 5.9M20.94 33.21l-4.29 5.9M19.05 27.39l-6.94-2.25" '
        'stroke="#14121F" stroke-width="1.6" stroke-linecap="round"/>'
        '<path d="M16.5 15v4.2c0 1.9 3.4 3.2 7.5 3.2s7.5-1.3 7.5-3.2V15" fill="#1E1B2E" stroke="#14121F" '
        'stroke-width="1.6" stroke-linejoin="round"/>'
        '<path d="M24 6.5 39 11.8 24 17.1 9 11.8z" fill="#3A3552" stroke="#14121F" stroke-width="1.6" '
        'stroke-linejoin="round"/>'
        '<path d="M24 11.8 35.5 13.6v6" fill="none" stroke="#F5C400" stroke-width="1.6" stroke-linecap="round"/>'
        '<path d="M34.2 19.2h2.6l.7 3.4h-4z" fill="#F5C400" stroke="#14121F" stroke-width="1" stroke-linejoin="round"/>'
        '</svg>',

    /// Tenis: turkuaz raket ve tenis topu.
    'tennis': '<svg viewBox="0 0 48 48"><g transform="rotate(35 21 19)">'
        '<path d="M19.4 30h3.2l.6 4h-4.4z" fill="#1D7881"/>'
        '<rect x="19" y="33" width="4" height="12" rx="2" fill="#1E1B2E" stroke="#14121F" stroke-width="1.2"/>'
        '<ellipse cx="21" cy="18" rx="10.5" ry="12.5" fill="#F4FBFC"/>'
        '<path d="M16 7.5v21M21 5.5v25M26 7.5v21M11.5 12h19M10.5 18h21M11.5 24h19" stroke="#9CC9D2" '
        'stroke-width="1.1"/>'
        '<ellipse cx="21" cy="18" rx="10.5" ry="12.5" fill="none" stroke="#1D7881" stroke-width="3"/>'
        '<ellipse cx="21" cy="18" rx="12" ry="14" fill="none" stroke="#14121F" stroke-width="1.2"/></g>'
        '<circle cx="37" cy="37" r="7.5" fill="#D9EA3C" stroke="#14121F" stroke-width="1.6"/>'
        '<path d="M31.2 33c3.2 2.4 3.2 5.6 0 8M42.8 33c-3.2 2.4-3.2 5.6 0 8" fill="none" stroke="#FFFFFF" '
        'stroke-width="1.5" stroke-linecap="round"/></svg>',

    /// Gençlik merkezleri: haritadaki gençlik merkezi binası.
    'building': CategoryArt.svgs['building']!,

    /// Oyunlar: mor kumanda, renkli düğmeler ve parıltılar.
    'game': '<svg viewBox="0 0 48 48">'
        '<path d="M14 14h20a9 9 0 0 1 8.8 7.2l1.9 9.6a5.2 5.2 0 0 1-9 4.4L31.5 31h-15l-4.2 4.2a5.2 5.2 0 0 1-9-4.4l1.9-9.6'
        'A9 9 0 0 1 14 14z" fill="#7A4FD6" stroke="#14121F" stroke-width="1.8" stroke-linejoin="round"/>'
        '<path d="M20 16.8h8" stroke="#FFFFFF" stroke-opacity=".45" stroke-width="1.8" stroke-linecap="round"/>'
        '<path d="M13.4 18.4h3.2v3h3v3.2h-3v3h-3.2v-3h-3v-3.2h3z" fill="#FFFFFF" stroke="#14121F" stroke-width="1.1" '
        'stroke-linejoin="round"/>'
        '<circle cx="33" cy="19.4" r="2.1" fill="#F5C400" stroke="#14121F" stroke-width="1.1"/>'
        '<circle cx="37" cy="23.2" r="2.1" fill="#E0609A" stroke="#14121F" stroke-width="1.1"/>'
        '<circle cx="29" cy="23.2" r="2.1" fill="#A8E6CF" stroke="#14121F" stroke-width="1.1"/>'
        '<circle cx="33" cy="27" r="2.1" fill="#2BB3C0" stroke="#14121F" stroke-width="1.1"/>'
        '<path d="M40 3.5l1 2.3 2.3 1-2.3 1-1 2.3-1-2.3-2.3-1 2.3-1z" fill="#F5C400" stroke="#14121F" stroke-width="1" '
        'stroke-linejoin="round"/>'
        '<path d="M8 7l.6 1.4 1.4.6-1.4.6L8 11l-.6-1.4L6 9l1.4-.6z" fill="#E0609A"/></svg>',

    /// Anketler: turuncu pano, iki işaretli kutu ve bir boş kutu.
    'poll': '<svg viewBox="0 0 48 48">'
        '<rect x="10" y="8.5" width="28" height="35" rx="4" fill="#F5A800" stroke="#14121F" stroke-width="1.8"/>'
        '<rect x="13.5" y="12.5" width="21" height="27.5" rx="2" fill="#FFFFFF" stroke="#14121F" stroke-width="1.4"/>'
        '<rect x="18" y="5.5" width="12" height="6.5" rx="2.2" fill="#1D7881" stroke="#14121F" stroke-width="1.6"/>'
        '<rect x="16.5" y="16.5" width="5.5" height="5.5" rx="1.4" fill="#8CC63F" stroke="#14121F" stroke-width="1.2"/>'
        '<rect x="16.5" y="24" width="5.5" height="5.5" rx="1.4" fill="#8CC63F" stroke="#14121F" stroke-width="1.2"/>'
        '<rect x="16.5" y="31.5" width="5.5" height="5.5" rx="1.4" fill="#FFFFFF" stroke="#14121F" stroke-width="1.2"/>'
        '<path d="M17.9 19.3l1.3 1.3 2.2-2.6M17.9 26.8l1.3 1.3 2.2-2.6" fill="none" stroke="#FFFFFF" stroke-width="1.3" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
        '<path d="M25 19.2h7M25 26.7h5M25 34.2h6.5" stroke="#C9C7D2" stroke-width="2.2" stroke-linecap="round"/></svg>',
  };
}

/// Kısayol karosu: açık zemin, altta ince koyu kenar (basılabilir düğme hissi), ortada renkli çizim. Dar sütunda karo
/// sütuna sığacak kadar küçülür.
class HomeShortcutTile extends StatelessWidget {
  const HomeShortcutTile({super.key, required this.kind, required this.svg, this.size = 64});

  /// Zemin rengi için anahtar ([HomeShortcutArt.tileColor]).
  final String kind;
  final String svg;
  final double size;

  /// Alttaki koyu kenarın kalınlığı.
  static const lip = 3.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final s = math.min(size, c.maxWidth);
          final fill = HomeShortcutArt.tileColor(kind);
          final radius = BorderRadius.circular(s * 22 / 64);
          final art = s * HomeShortcutArt.artRatio;
          return SizedBox.square(
            dimension: s,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Color.alphaBlend(const Color(0x121E1B2E), fill), borderRadius: radius),
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  width: s,
                  height: s - lip,
                  padding: const EdgeInsets.only(top: lip),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: fill, borderRadius: radius),
                  child: SvgArt(svg, width: art, height: art),
                ),
              ),
            ),
          );
        },
      );
}

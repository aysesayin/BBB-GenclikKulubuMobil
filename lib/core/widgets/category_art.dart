import 'package:flutter/widgets.dart';

import 'app_icon.dart';

/// Kategori çizimi: harita iğnesinde, kategori çipinde, önizleme kartında ve Keşfet'teki "Yakınındaki Yerler"de aynı
/// renkli resim. Beyaz ya da açık zemin üstünde durmak için çizildi; renkler temadan bağımsızdır (çıkartma gibi).
/// Tanınmayan anahtarda konum iğnesi çizilir. Hangi yerin/etkinliğin/fırsatın hangi çizimi aldığı `map_art.dart`'ta.
class CategoryArt extends StatelessWidget {
  const CategoryArt(this.kind, {super.key, this.size = 24});

  /// [svgs] anahtarı (`building`, `ball`, `music`, `food` …).
  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) => SvgArt(svgs[kind] ?? svgs['pin']!, width: size, height: size);

  static const svgs = <String, String>{
    /// Gençlik merkezi: düz çatılı modern bina, yıldızlı tabela, cam giriş (ev gibi görünmesin diye beşik çatı yok).
    'building':
        '<svg viewBox="0 0 24 24"><rect x="1.5" y="20" width="21" height="2.2" rx="1.1" fill="#8CC63F"/>'
        '<rect x="3" y="9.6" width="18" height="10.6" fill="#E1F4F6" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<rect x="2.2" y="8" width="19.6" height="2.3" rx=".6" fill="#1D7881" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<rect x="8.4" y="2.6" width="7.2" height="5.6" rx="1.2" fill="#E0609A" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<path d="M12 3.2l.95 1.95 2.15.3-1.55 1.5.37 2.13L12 8.07l-1.92 1.01.37-2.13-1.55-1.5 2.15-.3z" '
        'fill="#F5C400"/><rect x="4.4" y="11.4" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="4.4" y="15.2" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="16.2" y="11.4" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="16.2" y="15.2" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="8.8" y="11.2" width="6.4" height="1.3" rx=".4" fill="#F5A800" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<rect x="9.6" y="12.5" width="4.8" height="7.7" fill="#2BB3C0" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><path d="M12 12.6v7.5" stroke="#14121F" stroke-width=".7"/></svg>',
    /// Gençlik ve spor merkezi: gençlik merkezi binası, önünde futbol topu.
    'complex':
        '<svg viewBox="0 0 24 24"><g transform="translate(-1.6 0)">'
        '<rect x="1.5" y="20" width="21" height="2.2" rx="1.1" fill="#8CC63F"/>'
        '<rect x="3" y="9.6" width="18" height="10.6" fill="#E1F4F6" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<rect x="2.2" y="8" width="19.6" height="2.3" rx=".6" fill="#1D7881" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<rect x="8.4" y="2.6" width="7.2" height="5.6" rx="1.2" fill="#E0609A" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<path d="M12 3.2l.95 1.95 2.15.3-1.55 1.5.37 2.13L12 8.07l-1.92 1.01.37-2.13-1.55-1.5 2.15-.3z" '
        'fill="#F5C400"/><rect x="4.4" y="11.4" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="4.4" y="15.2" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="16.2" y="11.4" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="16.2" y="15.2" width="3.4" height="2.6" rx=".4" fill="#2BB3C0"/>'
        '<rect x="8.8" y="11.2" width="6.4" height="1.3" rx=".4" fill="#F5A800" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<rect x="9.6" y="12.5" width="4.8" height="7.7" fill="#2BB3C0" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><path d="M12 12.6v7.5" stroke="#14121F" stroke-width=".7"/></g>'
        '<circle cx="18.2" cy="17.6" r="4.6" fill="#FFFFFF" stroke="#14121F" stroke-width="1"/>'
        '<path d="M18.2 15.7l1.8 1.3-.7 2.1h-2.2l-.7-2.1z" fill="#14121F"/>'
        '<path d="M18.2 15.7v-2.6M20 17l2.5-.8M19.3 19.1l1.5 2.1M17.1 19.1l-1.5 2.1M16.4 17l-2.5-.8" '
        'stroke="#14121F" stroke-width=".8"/></svg>',
    /// Futbol topu: ışıklı gövde, beşgen yamalar ve dikişler.
    'ball':
        '<svg viewBox="4 4 92 92"><defs><clipPath id="ca-ball-c"><circle cx="50" cy="50" r="44"/></clipPath>'
        '<radialGradient id="ca-ball-g" cx="38%" cy="32%" r="75%"><stop offset="0" stop-color="#FFFFFF"/>'
        '<stop offset=".7" stop-color="#F1F0F4"/><stop offset="1" stop-color="#C9C7D2"/></radialGradient></defs>'
        '<circle cx="50" cy="50" r="44" fill="url(#ca-ball-g)"/><g clip-path="url(#ca-ball-c)">'
        '<path d="M50 35.9V25.4M63.4 45.6l10-3.2M58.3 61.4l6.2 8.5M41.7 61.4l-6.2 8.5M36.6 45.6l-10-3.2M64.2 '
        '15l14.7 10.7M87.7 52.7l-5.6 17.2M59 86.7H41M17.9 69.9l-5.6-17.2M21.1 25.7 35.8 15" stroke="#14121F" '
        'stroke-opacity=".6" stroke-width="3.4" stroke-linecap="round" fill="none"/><path d="M50 35.9 63.4 45.6 '
        '58.3 61.4H41.7L36.6 45.6zM50 25.4 35.8 15 41.2-1.7H58.8L64.2 15zM73.4 42.4 78.9 25.7H96.5l5.4 16.7-14.2 '
        '10.3zM64.5 69.9H82.1l5.4 16.8-14.2 10.3L59 86.7zM35.5 69.9 41 86.7 26.7 97 12.5 86.7l5.4-16.8zM26.6 42.4 '
        '12.3 52.7-1.9 42.4 3.5 25.7H21.1z" fill="#14121F"/><ellipse cx="33" cy="31" rx="9.5" ry="5.2" '
        'transform="rotate(-35 33 31)" fill="#FFFFFF" fill-opacity=".6"/></g>'
        '<circle cx="50" cy="50" r="44" fill="none" stroke="#14121F" stroke-width="5"/></svg>',
    /// Okçuluk hedefi (beyaz, siyah, mavi, kırmızı, sarı) ve tüylü ok.
    'target':
        '<svg viewBox="0 0 24 24">'
        '<circle cx="11" cy="13" r="10" fill="#FFFFFF" stroke="#14121F" stroke-width=".9"/>'
        '<circle cx="11" cy="13" r="8" fill="#14121F"/><circle cx="11" cy="13" r="6" fill="#2B8FE0"/>'
        '<circle cx="11" cy="13" r="4" fill="#E5484D"/><circle cx="11" cy="13" r="2" fill="#F5C400"/>'
        '<path d="M12 12 21.5 2.5" stroke="#FFFFFF" stroke-width="2.8" stroke-linecap="round"/>'
        '<path d="M12 12 21.5 2.5" stroke="#7A4A22" stroke-width="1.4" stroke-linecap="round"/>'
        '<path d="M21.5 2.5 22.9 4.3 19 5zM21.5 2.5 19.7 1.1 19 5z" fill="#E0609A" stroke="#FFFFFF" '
        'stroke-width=".5" stroke-linejoin="round"/></svg>',
    /// Havuz: pembe-beyaz can simidi.
    'pool':
        '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.5" fill="#E0609A"/>'
        '<path d="M12 2.5v4.6M12 16.9v4.6M2.5 12h4.6M16.9 12h4.6" stroke="#FFFFFF" stroke-width="3.4"/>'
        '<circle cx="12" cy="12" r="9.5" fill="none" stroke="#14121F" stroke-width=".9"/>'
        '<circle cx="12" cy="12" r="4.9" fill="#FFFFFF" stroke="#14121F" stroke-width=".9"/></svg>',
    /// Tenis topu.
    'tennis':
        '<svg viewBox="0 0 24 24">'
        '<circle cx="12" cy="12" r="9.5" fill="#D9EA3C" stroke="#7F9418" stroke-width=".9"/><path d="M4.6 6.4c3.4 '
        '2.8 3.4 8.4 0 11.2M19.4 6.4c-3.4 2.8-3.4 8.4 0 11.2" stroke="#FFFFFF" stroke-width="1.7" '
        'stroke-linecap="round" fill="none"/><ellipse cx="9" cy="7.4" rx="2.4" ry="1.3" transform="rotate(-35 9 '
        '7.4)" fill="#FFFFFF" fill-opacity=".5"/></svg>',
    /// Tiyatro: gülen ve üzgün iki maske.
    'theatre':
        '<svg viewBox="0 0 24 24"><g transform="rotate(14 15.75 7)"><path d="M10.5 2.5h10.5v6.2a5.25 5.25 0 0 '
        '1-10.5 0z" fill="#E0609A" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<circle cx="13.3" cy="5.2" r=".95" fill="#14121F"/><circle cx="18.2" cy="5.2" r=".95" fill="#14121F"/>'
        '<path d="M13.4 10q2.35-1.8 4.7 0" stroke="#14121F" stroke-width=".9" stroke-linecap="round" fill="none"/>'
        '</g><g transform="rotate(-10 8.25 12)"><path d="M3 8h10.5v6.2a5.25 5.25 0 0 1-10.5 0z" fill="#F5C400" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<circle cx="5.9" cy="10.7" r=".95" fill="#14121F"/><circle cx="10.6" cy="10.7" r=".95" fill="#14121F"/>'
        '<path d="M5.8 13.4q2.45 2.2 4.9 0" stroke="#14121F" stroke-width=".9" stroke-linecap="round" fill="none"/>'
        '</g></svg>',
    /// Kültür / müze: sütunlu yapı.
    'museum':
        '<svg viewBox="0 0 24 24"><rect x="2.5" y="19.6" width="19" height="2.2" rx=".6" fill="#C9C7D2" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><path d="M2.5 9 12 3.5 21.5 9z" '
        'fill="#1D7881" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<circle cx="12" cy="7" r="1" fill="#F5C400"/><rect x="3" y="9" width="18" height="2" fill="#FCE5B2" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><path d="M4.6 11h2v8.6h-2zM8.9 '
        '11h2v8.6h-2zM13.1 11h2v8.6h-2zM17.4 11h2v8.6h-2z" fill="#FFFFFF" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/></svg>',
    /// Galeri / sanat: çerçeveli manzara tablosu.
    'gallery':
        '<svg viewBox="0 0 24 24"><rect x="2.5" y="4" width="19" height="16" rx="1.2" fill="#F5A800" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<rect x="5" y="6.5" width="14" height="11" fill="#AEE2E7"/>'
        '<circle cx="15.6" cy="9.6" r="1.6" fill="#F5C400"/>'
        '<path d="M5 17.5v-3.4l4-3.6 3.5 3 2.5-2 4 3.6v2.4z" fill="#8CC63F"/>'
        '<rect x="5" y="6.5" width="14" height="11" fill="none" stroke="#14121F" stroke-width=".7"/></svg>',
    /// Sosyal: iki kişi.
    'social':
        '<svg viewBox="0 0 24 24"><circle cx="15.6" cy="7.4" r="3" fill="#FCE5B2" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M15.6 4.4a3 3 0 0 1 3 2.6c-1.6.2-3.6-.3-4.8-1.6a3 3 0 0 1 1.8-1z" fill="#7A4A22"/>'
        '<path d="M10.6 20a5 5 0 0 1 10 0z" fill="#2BB3C0" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><circle cx="8.5" cy="9.2" r="3.2" fill="#FCE5B2" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M5.4 8.6a3.2 3.2 0 0 1 6.2-.4c-1.9.4-4.3.5-6.2.4z" fill="#14121F"/><path d="M3 21.6a5.5 5.5 0 0 '
        '1 11 0z" fill="#E0609A" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/></svg>',
    /// Genel etkinlik: takvim yaprağı.
    'calendar':
        '<svg viewBox="0 0 24 24"><rect x="3" y="4.5" width="18" height="16.5" rx="2" fill="#FFFFFF" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><path d="M3 6.5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 '
        '2v3H3z" fill="#E5484D" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<rect x="7" y="2.4" width="1.8" height="4.2" rx=".9" fill="#14121F"/>'
        '<rect x="15.2" y="2.4" width="1.8" height="4.2" rx=".9" fill="#14121F"/><path d="M5.8 '
        '11.8h2.6v2.4H5.8zM10.7 11.8h2.6v2.4h-2.6zM15.6 11.8h2.6v2.4h-2.6zM5.8 16h2.6v2.4H5.8zM10.7 '
        '16h2.6v2.4h-2.6z" fill="#C9C7D2"/><rect x="15.6" y="16" width="2.6" height="2.4" fill="#F5A800"/></svg>',
    /// Konser / müzik: iki nota.
    'music':
        '<svg viewBox="0 0 24 24"><path d="M8.6 6.6 20 3.8v3.4L8.6 10z" fill="#6E0B75" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M8.6 7.2v10.4M20 4.4v10.2" stroke="#6E0B75" stroke-width="1.8"/><ellipse cx="6.2" cy="17.8" '
        'rx="3" ry="2.3" transform="rotate(-20 6.2 17.8)" fill="#6E0B75" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><ellipse cx="17.6" cy="14.8" rx="3" ry="2.3" transform="rotate(-20 17.6 14.8)" '
        'fill="#E0609A" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><ellipse cx="5.4" cy="17.1" '
        'rx="1" ry=".55" transform="rotate(-20 5.4 17.1)" fill="#FFFFFF" fill-opacity=".7"/><ellipse cx="16.8" '
        'cy="14.1" rx="1" ry=".55" transform="rotate(-20 16.8 14.1)" fill="#FFFFFF" fill-opacity=".7"/>'
        '<path d="M3.5 4.5l.6 1.4 1.4.6-1.4.6-.6 1.4-.6-1.4-1.4-.6 1.4-.6z" fill="#F5C400"/></svg>',
    /// Doğa yürüyüşü: karlı dağ, güneş.
    'nature':
        '<svg viewBox="0 0 24 24"><circle cx="18.4" cy="5.6" r="2.6" fill="#F5C400"/><path d="M1.8 20.5 9.5 6l7.7 '
        '14.5z" fill="#6F8FB3" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M7.4 10 9.5 6l2.1 4-1.05-.7-1.05.9-1.05-.9z" fill="#FFFFFF"/><path d="M11.5 20.5 16.4 12l4.9 '
        '8.5z" fill="#557926" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<rect x="1.5" y="20" width="21" height="2.2" rx="1.1" fill="#8CC63F"/></svg>',
    /// Kamp: çadır ve bayrak.
    'camp':
        '<svg viewBox="0 0 24 24"><rect x="1.5" y="20" width="21" height="2.2" rx="1.1" fill="#8CC63F"/>'
        '<path d="M12 4.2 2.5 20.4h19z" fill="#F5A800" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M12 10.2 9 20.4h6z" fill="#14121F" fill-opacity=".8"/>'
        '<path d="M12 4.3V1.4" stroke="#14121F" stroke-width=".9" stroke-linecap="round"/>'
        '<path d="M12 1.5h3.2l-.9 1.1.9 1.1H12z" fill="#E0609A"/></svg>',
    /// Atölye / kariyer: parlayan ampul.
    'idea':
        '<svg viewBox="0 0 24 24"><path d="M12 .9v1.8M4.4 3.9l1.3 1.3M19.6 3.9l-1.3 1.3M1.9 10.6h1.8M20.3 '
        '10.6h1.8" stroke="#F5A800" stroke-width="1.3" stroke-linecap="round"/><path d="M12 4.3a6.3 6.3 0 0 0-3.8 '
        '11.3c.8.6 1.2 1.4 1.2 2.2h5.2c0-.8.4-1.6 1.2-2.2A6.3 6.3 0 0 0 12 4.3z" fill="#F5C400" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/><path d="M9.5 8.4a3.2 3.2 0 0 1 2.2-1.6" stroke="#FFFFFF" '
        'stroke-width="1.2" stroke-linecap="round" fill="none"/><rect x="9.2" y="17.8" width="5.6" height="3.6" '
        'rx="1" fill="#C9C7D2" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M9.4 19.6h5.2" stroke="#14121F" stroke-width=".7"/></svg>',
    /// Kurs / eğitim: mezuniyet kepi.
    'cap':
        '<svg viewBox="0 0 24 24"><path d="M6 11.4V16c0 1.7 2.7 3 6 3s6-1.3 6-3v-4.6L12 14.3z" fill="#3A3650" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><path d="M12 4 22.5 9 12 14 1.5 9z" '
        'fill="#1E1B2E" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M12 9l7.6 1.6v5.6" stroke="#F5A800" stroke-width="1.2" fill="none" stroke-linecap="round"/>'
        '<rect x="18.8" y="15.4" width="1.6" height="3.4" rx=".6" fill="#F5A800"/>'
        '<circle cx="12" cy="9" r=".95" fill="#F5A800"/></svg>',
    /// Bilim / robotik: robot.
    'science':
        '<svg viewBox="0 0 24 24"><path d="M12 2.8v2.4" stroke="#14121F" stroke-width=".9"/>'
        '<circle cx="12" cy="2.4" r="1.3" fill="#E5484D"/><rect x="2" y="8.8" width="2.4" height="4.6" rx="1" '
        'fill="#2BB3C0" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><rect x="19.6" y="8.8" '
        'width="2.4" height="4.6" rx="1" fill="#2BB3C0" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><rect x="4" y="5" width="16" height="12.4" rx="3" fill="#AEE2E7" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><circle cx="8.8" cy="10.2" r="2" '
        'fill="#FFFFFF" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><circle cx="15.2" cy="10.2" '
        'r="2" fill="#FFFFFF" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<circle cx="9.1" cy="10.4" r=".9" fill="#14121F"/><circle cx="15.5" cy="10.4" r=".9" fill="#14121F"/>'
        '<rect x="8" y="13.6" width="8" height="1.9" rx=".95" fill="#14121F"/>'
        '<path d="M10 13.7v1.7M12 13.7v1.7M14 13.7v1.7" stroke="#FFFFFF" stroke-width=".5"/><path d="M5.5 '
        '22.6v-1a3 3 0 0 1 3-3h7a3 3 0 0 1 3 3v1z" fill="#6E0B75" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/></svg>',
    /// Ulaşım: otobüs.
    'bus':
        '<svg viewBox="0 0 24 24">'
        '<path d="M4 7H2.6v3M20 7h1.4v3" stroke="#14121F" stroke-width=".9" fill="none" stroke-linecap="round"/>'
        '<rect x="5.4" y="18" width="3.4" height="3.6" rx="1" fill="#14121F"/>'
        '<rect x="15.2" y="18" width="3.4" height="3.6" rx="1" fill="#14121F"/><rect x="4" y="2.8" width="16" '
        'height="16.4" rx="3" fill="#2BB3C0" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<rect x="8" y="3.6" width="8" height="1.5" rx=".5" fill="#F5C400"/><rect x="6" y="6.2" width="12" '
        'height="6" rx="1.2" fill="#E1F4F6" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<circle cx="7.6" cy="15.4" r="1.35" fill="#F5C400" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><circle cx="16.4" cy="15.4" r="1.35" fill="#F5C400" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/>'
        '<rect x="10" y="14.7" width="4" height="1.4" rx=".6" fill="#1D7881"/></svg>',
    /// Eğlence: oyun kolu.
    'game':
        '<svg viewBox="0 0 24 24"><path d="M7 7h10a5 5 0 0 1 4.9 6l-.9 4.4a2.6 2.6 0 0 1-4.5 1.2L14.3 16H9.7l-2.2 '
        '2.6A2.6 2.6 0 0 1 3 17.4L2.1 13A5 5 0 0 1 7 7z" fill="#6E0B75" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<path d="M6.2 10.2h1.6v1.6h1.6v1.6H7.8V15H6.2v-1.6H4.6v-1.6h1.6z" fill="#FFFFFF"/>'
        '<circle cx="16.2" cy="10.6" r="1" fill="#F5C400"/><circle cx="18.2" cy="12.5" r="1" fill="#8CC63F"/>'
        '<circle cx="14.2" cy="12.5" r="1" fill="#2BB3C0"/><circle cx="16.2" cy="14.4" r="1" fill="#E0609A"/></svg>',
    /// Yemek: hamburger.
    'food':
        '<svg viewBox="0 0 24 24"><path d="M3.5 18h17v1a2.5 2.5 0 0 1-2.5 2.5H6A2.5 2.5 0 0 1 3.5 19z" '
        'fill="#F5A800" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><rect x="3" y="14.2" '
        'width="18" height="3.4" rx="1.6" fill="#7A4A22" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><path d="M3.5 13h17l-2.6 2.3-2-1.5H3.5z" fill="#F5C400"/><path d="M3 '
        '11.6h18l-1.5 1.7-1.5-1-1.5 1-1.5-1-1.5 1-1.5-1-1.5 1-1.5-1-1.5 1-1.5-1-1.5 1z" fill="#8CC63F"/>'
        '<path d="M3.5 11.2a8.5 6.2 0 0 1 17 0z" fill="#F5A800" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/><path d="M7.8 7.6h1.2M11.6 6.4h1.2M15.4 7.8h1.2M10 9.1h1.2M13.6 9.3h1.2" '
        'stroke="#FFF3D6" stroke-width=".9" stroke-linecap="round"/></svg>',
    /// Kitap.
    'book':
        '<svg viewBox="0 0 24 24"><rect x="4.5" y="2.5" width="15.5" height="18.5" rx="1.6" fill="#E5484D" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M7.6 2.6v18.3" stroke="#14121F" stroke-opacity=".35" stroke-width="1.2"/><rect x="6.2" y="18.6" '
        'width="13.8" height="2.2" fill="#FFF3D6" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<rect x="9.6" y="6" width="8" height="3.6" rx=".7" fill="#FFF3D6"/><path d="M15.6 18.6v4.4l1.3-1.1 1.3 '
        '1.1v-4.4z" fill="#F5C400" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/></svg>',
    /// Teknoloji: telefon.
    'phone':
        '<svg viewBox="0 0 24 24"><rect x="6" y="1.8" width="12" height="20.4" rx="2.4" fill="#1E1B2E"/>'
        '<rect x="7.3" y="4.4" width="9.4" height="14.8" rx="1" fill="#2BB3C0"/>'
        '<rect x="10" y="2.6" width="4" height=".9" rx=".45" fill="#4A4660"/>'
        '<rect x="8.4" y="5.8" width="2" height="2" rx=".5" fill="#F5C400"/>'
        '<rect x="11" y="5.8" width="2" height="2" rx=".5" fill="#E0609A"/>'
        '<rect x="13.6" y="5.8" width="2" height="2" rx=".5" fill="#8CC63F"/>'
        '<rect x="8.4" y="8.6" width="2" height="2" rx=".5" fill="#FFFFFF"/>'
        '<rect x="11" y="8.6" width="2" height="2" rx=".5" fill="#F5A800"/>'
        '<rect x="13.6" y="8.6" width="2" height="2" rx=".5" fill="#FFFFFF" fill-opacity=".7"/>'
        '<circle cx="12" cy="20.7" r=".6" fill="#6B6880"/></svg>',
    /// Güzellik: parıltı.
    'sparkle':
        '<svg viewBox="0 0 24 24"><path d="M10 3l1.9 5.6 5.6 1.9-5.6 1.9L10 18l-1.9-5.6-5.6-1.9 5.6-1.9z" '
        'fill="#E0609A" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><path d="M18 13l.95 2.8 '
        '2.8.95-2.8.95L18 20.5l-.95-2.8-2.8-.95 2.8-.95z" fill="#F5C400" stroke="#14121F" stroke-width=".9" '
        'stroke-linejoin="round"/>'
        '<path d="M18.5 2.5l.6 1.6 1.6.6-1.6.6-.6 1.6-.6-1.6-1.6-.6 1.6-.6z" fill="#2BB3C0"/></svg>',
    /// Sağlık: artılı kalp.
    'health':
        '<svg viewBox="0 0 24 24"><path d="M12 21s-8.5-5.2-8.5-11.2A4.8 4.8 0 0 1 12 7a4.8 4.8 0 0 1 8.5 2.8C20.5 '
        '15.8 12 21 12 21z" fill="#E5484D" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<path d="M10.6 9.6h2.8v2.3h2.3v2.8h-2.3V17h-2.8v-2.3H8.3v-2.8h2.3z" fill="#FFFFFF"/><ellipse cx="6.8" '
        'cy="9.6" rx="1.4" ry=".8" transform="rotate(-40 6.8 9.6)" fill="#FFFFFF" fill-opacity=".55"/></svg>',
    /// Alışveriş: çanta.
    'bag':
        '<svg viewBox="0 0 24 24"><path d="M4.5 8h15l-1 13a1.5 1.5 0 0 1-1.5 1.4H7a1.5 1.5 0 0 1-1.5-1.4z" '
        'fill="#F5A800" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><path d="M8.5 10.4V6a3.5 3.5 0 '
        '0 1 7 0v4.4" stroke="#14121F" stroke-width="1.2" fill="none" stroke-linecap="round"/>'
        '<circle cx="8.5" cy="10.4" r=".7" fill="#14121F"/><circle cx="15.5" cy="10.4" r=".7" fill="#14121F"/>'
        '<rect x="8.6" y="13.4" width="6.8" height="4.2" rx="1" fill="#FFFFFF"/>'
        '<path d="M12 16.6s-1.8-1-1.8-2a.9.9 0 0 1 1.8-.3.9.9 0 0 1 1.8.3c0 1-1.8 2-1.8 2z" fill="#E0609A"/></svg>',
    /// Turizm: dünya.
    'globe':
        '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.5" fill="#2B8FE0" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/><path d="M7 5.4c1.5.8 2 2.2 1.2 3.5-.8 1.2-.3 2.4 1 2.8 1.4.4 '
        '1.6 1.9.6 3l-1.4 1.5c-.8.9-2.4.5-2.8-.7L4.1 12A8 8 0 0 1 7 5.4zM14 3.7c1.8.3 3.6 1.3 4.8 2.7l-1.2 '
        '1.4c-.7.8-1.9.8-2.6 0l-.8-1c-.6-.7-.6-1.8 0-2.5zM15.5 13c1.2-.6 2.7-.2 3.4 1l.6 1a8.5 8.5 0 0 1-3.9 '
        '4.4c-.9.4-1.9-.3-1.9-1.3v-2.4c0-1 .6-2.1 1.8-2.7z" fill="#8CC63F"/>'
        '<ellipse cx="8" cy="6.6" rx="2.2" ry="1" transform="rotate(-35 8 6.6)" fill="#FFFFFF" fill-opacity=".35"/>'
        '</svg>',
    /// Genel fırsat: indirim etiketi.
    'tag':
        '<svg viewBox="0 0 24 24"><path d="M3 4.5A1.5 1.5 0 0 1 4.5 3h7.4c.4 0 .8.2 1.1.4l8.3 8.4a1.5 1.5 0 0 1 0 '
        '2.1l-7.4 7.4a1.5 1.5 0 0 1-2.1 0L3.4 13a1.5 1.5 0 0 1-.4-1.1z" fill="#F5C400" stroke="#14121F" '
        'stroke-width=".9" stroke-linejoin="round"/><circle cx="7.5" cy="7.5" r="1.6" fill="#FFFFFF" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/>'
        '<circle cx="11.4" cy="12" r="1.1" fill="none" stroke="#14121F" stroke-width=".9"/>'
        '<circle cx="15.4" cy="16" r="1.1" fill="none" stroke="#14121F" stroke-width=".9"/>'
        '<path d="M15.9 11.5l-4.9 4.9" stroke="#14121F" stroke-width="1" stroke-linecap="round"/></svg>',
    /// Tanınmayan tür: konum iğnesi.
    'pin':
        '<svg viewBox="0 0 24 24"><path d="M12 22s-7-6.2-7-12a7 7 0 0 1 14 0c0 5.8-7 12-7 12z" fill="#E5484D" '
        'stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/><circle cx="12" cy="10" r="2.8" '
        'fill="#FFFFFF" stroke="#14121F" stroke-width=".9" stroke-linejoin="round"/></svg>',
  };
}

/// Liste ve önizleme karosu: kategorinin pastel karosu, ortasında beyaz daire içinde [CategoryArt] (harita iğnesiyle aynı
/// dil). Çizim, koyu temada da beyaz zemin üstünde kalsın diye daireye konur.
class CategoryArtTile extends StatelessWidget {
  const CategoryArtTile(this.kind, {super.key, required this.color, this.size = 58, this.radius = 18});

  final String kind;
  final Color color;
  final double size, radius;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
        child: Container(
          width: size * .78,
          height: size * .78,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: Color(0xFFFFFFFF), shape: BoxShape.circle),
          child: CategoryArt(kind, size: size * .52),
        ),
      );
}

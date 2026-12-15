import 'package:flutter/widgets.dart';

import '../../../core/widgets/app_icon.dart';

/// Tesis fotoğrafının köşesindeki çıkartma (T1). Anahtar `HomeBanner.icon`:
/// building → bilet · target → hedef ve ok · pool → can simidi · tennis → raket · diğerleri (ball, null) → futbol topu.
///
/// Çizimler S1-Tesis-T1 ve Slayt-S1-Sahne tasarımlarından; renkler sabit (açık ve koyu temada aynı). Hareket yok,
/// süzülmeyi çağıran verir.
class HomeFacilitySticker extends StatelessWidget {
  const HomeFacilitySticker(this.kind, {super.key, this.scale = 1});

  /// `HomeBanner.icon` anahtarı.
  final String? kind;

  /// Tasarım ölçüsünün çarpanı.
  final double scale;

  /// 353×202 kart tasarımındaki ölçü: bilet 88×62, top 56×63, hedef 60×60, can simidi 60×60, raket 35×64.
  static Size designSize(String? kind) => _Sticker.of(kind).size;

  @override
  Widget build(BuildContext context) {
    final sticker = _Sticker.of(kind);
    final size = sticker.size * scale;
    return SvgArt(sticker.svg, width: size.width, height: size.height);
  }
}

enum _Sticker {
  ticket(_ticketSvg, Size(88, 62)),
  ball(_ballSvg, Size(56, 63)),
  target(_targetSvg, Size(60, 60)),
  lifebuoy(_lifebuoySvg, Size(60, 60)),
  racket(_racketSvg, Size(35, 64));

  const _Sticker(this.svg, this.size);

  final String svg;

  /// viewBox oranıyla aynı; yer gölgesi kutunun içinde.
  final Size size;

  static _Sticker of(String? kind) => switch (kind) {
    'building' => ticket,
    'target' => target,
    'pool' => lifebuoy,
    'tennis' => racket,
    _ => ball,
  };
}

/// Eğik bilet: kertikli kenar, kesik çizgi, turkuaz başlık, iki gri satır ve karekod karesi. Kesik çizgi tasarımda
/// `v112` (bilet altından bir çizgi taşıyordu); bilet içinde bitsin diye `v92`.
const _ticketSvg =
    '<svg viewBox="16 318 212 150"><g transform="rotate(-11 118 400)">'
    '<path d="M26 352a12 12 0 0 1 12-12h160a12 12 0 0 1 12 12v22a14 14 0 0 0 0 28v22a12 12 0 0 1-12 12H38a12 12 0 0 '
    '1-12-12v-22a14 14 0 0 0 0-28z" fill="#FFFFFF"/>'
    '<path d="M156 344v92" stroke="#E0DDDB" stroke-width="3" stroke-dasharray="7 7"/>'
    '<rect x="44" y="366" width="76" height="12" rx="6" fill="#2BB3C0"/>'
    '<rect x="44" y="388" width="94" height="9" rx="4.5" fill="#E0DDDB"/>'
    '<rect x="44" y="406" width="58" height="9" rx="4.5" fill="#E0DDDB"/>'
    '<rect x="170" y="378" width="30" height="30" rx="4" fill="#14121F"/></g></svg>';

/// Futbol topu: yer gölgesi, ışıklı gövde, beşgen yamalar ve dikişler, parlama.
const _ballSvg =
    '<svg viewBox="0 0 100 112"><ellipse cx="50" cy="104" rx="30" ry="6" fill="#000000" fill-opacity=".25"/>'
    '<defs><clipPath id="stk-ball-c"><circle cx="50" cy="50" r="44"/></clipPath>'
    '<radialGradient id="stk-ball-g" cx="38%" cy="32%" r="75%"><stop offset="0" stop-color="#FFFFFF"/>'
    '<stop offset=".7" stop-color="#F1F0F4"/><stop offset="1" stop-color="#C9C7D2"/></radialGradient></defs>'
    '<circle cx="50" cy="50" r="44" fill="url(#stk-ball-g)"/><g clip-path="url(#stk-ball-c)">'
    '<path d="M50.0 35.9L50.0 25.4 M63.4 45.6L73.4 42.4 M58.3 61.4L64.5 69.9 M41.7 61.4L35.5 69.9 '
    'M36.6 45.6L26.6 42.4 M64.2 15.0L78.9 25.7 M41.2 -1.7L33.0 -13.0 M58.8 -1.7L67.0 -13.0 M87.7 52.7L82.1 69.9 '
    'M96.5 25.7L104.7 14.3 M101.9 42.4L115.2 46.7 M59.0 86.7L41.0 86.7 M87.5 86.7L100.8 91.0 M73.3 97.0L73.3 111.0 '
    'M17.9 69.9L12.3 52.7 M26.7 97.0L26.7 111.0 M12.5 86.7L-0.8 91.0 M21.1 25.7L35.8 15.0 M-1.9 42.4L-15.2 46.7 '
    'M3.5 25.7L-4.7 14.3" stroke="#14121F" stroke-opacity=".55" stroke-width="2.1" stroke-linecap="round" '
    'fill="none"/>'
    '<path d="M50.0 35.9 L63.4 45.6 L58.3 61.4 L41.7 61.4 L36.6 45.6Z M50.0 25.4 L35.8 15.0 L41.2 -1.7 L58.8 -1.7 '
    'L64.2 15.0Z M73.4 42.4 L78.9 25.7 L96.5 25.7 L101.9 42.4 L87.7 52.7Z M64.5 69.9 L82.1 69.9 L87.5 86.7 '
    'L73.3 97.0 L59.0 86.7Z M35.5 69.9 L41.0 86.7 L26.7 97.0 L12.5 86.7 L17.9 69.9Z M26.6 42.4 L12.3 52.7 '
    'L-1.9 42.4 L3.5 25.7 L21.1 25.7Z" fill="#14121F" stroke="#14121F" stroke-width="1.5" stroke-linejoin="round"/>'
    '<ellipse cx="33.3" cy="31.5" rx="9.7" ry="5.3" transform="rotate(-35 33.3 31.5)" fill="#FFFFFF" '
    'fill-opacity=".55"/></g><circle cx="50" cy="50" r="44" fill="none" stroke="#14121F" stroke-width="3"/></svg>';

/// Okçuluk hedefi ve saplanmış ok, yer gölgesiyle.
const _targetSvg =
    '<svg viewBox="0 0 72 72"><ellipse cx="34" cy="68" rx="22" ry="4" fill="#000000" fill-opacity=".25"/>'
    '<circle cx="34" cy="36" r="28" fill="#FFFFFF"/><circle cx="34" cy="36" r="21" fill="#E0609A"/>'
    '<circle cx="34" cy="36" r="14" fill="#FFFFFF"/><circle cx="34" cy="36" r="7" fill="#F5A800"/>'
    '<path d="M35 35 64 6" stroke="#14121F" stroke-width="3.2" stroke-linecap="round"/>'
    '<path d="M58 4l8 0 0 8M54 8l8 0 0 8" stroke="#14121F" stroke-width="2.6" stroke-linecap="round" '
    'stroke-linejoin="round" fill="none"/></svg>';

/// Pembe can simidi, dört beyaz şerit; sahne çizimi (Havuzlar) dar viewBox ve yer gölgesiyle.
const _lifebuoySvg =
    '<svg viewBox="290 102 156 156"><ellipse cx="368" cy="247" rx="48" ry="9" fill="#000000" fill-opacity=".25"/>'
    '<circle cx="368" cy="172" r="66" fill="#E0609A"/><circle cx="368" cy="172" r="38" fill="#FFFFFF"/>'
    '<path d="M368 106v30M368 208v30M302 172h30M404 172h30" stroke="#FFFFFF" stroke-width="16"/></svg>';

/// Eğik tenis raketi: krem sap, koyu kabza, turkuaz kafa ve kirişler; sahne çizimi (Spor Okulları) dar viewBox ve
/// yer gölgesiyle.
const _racketSvg =
    '<svg viewBox="349 94 140 256"><defs><clipPath id="stk-racket-c"><ellipse cx="398" cy="156" rx="46" ry="58"/>'
    '</clipPath></defs><ellipse cx="412" cy="337" rx="38" ry="7" fill="#000000" fill-opacity=".25"/>'
    '<g transform="rotate(22 398 240)"><rect x="389" y="206" width="18" height="118" rx="9" fill="#FCE5B2"/>'
    '<rect x="385" y="300" width="26" height="30" rx="8" fill="#14121F" fill-opacity="0.7"/>'
    '<ellipse cx="398" cy="156" rx="46" ry="58" fill="#2BB3C0" fill-opacity="0.3"/>'
    '<g clip-path="url(#stk-racket-c)" stroke="#FFFFFF" stroke-opacity="0.7" stroke-width="2">'
    '<path d="M368 98v116M383 98v116M398 98v116M413 98v116M428 98v116"/>'
    '<path d="M350 118h96M350 138h96M350 158h96M350 178h96M350 198h96"/></g>'
    '<ellipse cx="398" cy="156" rx="46" ry="58" fill="none" stroke="#FFFFFF" stroke-width="12"/></g></svg>';

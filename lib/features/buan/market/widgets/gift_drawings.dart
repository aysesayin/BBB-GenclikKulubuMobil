import 'package:flutter/painting.dart';

import '../../widgets/buan_icons.dart';

/// Pazarın gölgeli ürün çizimleri (P2 tasarımı, 28 Ara 2026): 64×64 viewBox, üç dolgu katmanı + bir çizgi katmanı ve
/// yerde hafif gölge. Hepsi aynı açık karoda ([giftTile]) durur; renkler temadan bağımsızdır (karo hep açık).
///
/// Anahtar, hediyenin ikon anahtarıdır (`GiftMappers.icon`, `BuanIcons.byKey`). Deneyim hediyeleri (sinema, müze,
/// konser, kupa, havuz, kamp, gezi) bilet çizimi; içindeki simge uygulamanın çizgi ikonudur. Çizimi olmayan anahtarda
/// (ör. `heart`) null: çağıran çizgi ikonu kullanır.
String? giftDrawingSvg(String? key) {
  if (key == null) return null;
  return _cache[key] ??= _build(key);
}

/// Çizimlerin ortak açık karosu.
const giftTile = Color(0xFFF3F1F6);

final _cache = <String, String?>{};

class _Layer {
  const _Layer(this.d, this.color, [this.opacity = 1]);

  final String d;
  final String color;
  final double opacity;

  String fill() => '<path d="$d" fill="$color"${opacity < 1 ? ' fill-opacity="$opacity"' : ''}/>';
}

class _Drawing {
  const _Drawing(this.layers, this.line, this.lineColor);

  final List<_Layer> layers;
  final String line;
  final String lineColor;
}

const _floor = '<path d="M14 57a18 2.6 0 1 0 36 0a18 2.6 0 1 0 -36 0z" fill="#1E1B2E" fill-opacity=".08"/>';

String _svg(Iterable<_Layer> layers, String extra) => '<svg viewBox="0 0 64 64">$_floor${layers.map((l) => l.fill()).join()}$extra</svg>';

String _stroke(String d, String color, {double width = 2.2}) =>
    '<path d="$d" fill="none" stroke="$color" stroke-width="$width" stroke-linecap="round" stroke-linejoin="round"/>';

String? _build(String key) {
  if (_drawings[key] case final d?) return _svg(d.layers, _stroke(d.line, d.lineColor));
  if (_tickets[key] case final t?) {
    // Bilet gövdesi, kopçanın noktalı çizgisi ve ortada hediyenin çizgi ikonu (24'lük ikon 0,85 ölçekle 20 px).
    final icon = '<g transform="translate(15.8 21.8) scale(.85)">${_stroke(BuanIcons.byKey(key), '#FFFFFF', width: 2.2)}</g>';
    return _svg([_Layer(_ticket, t.$1), _Layer(_ticketStub, t.$2), _Layer(_ticketTop, t.$3)], _stroke(_perforation, '#FFFFFF') + icon);
  }
  return null;
}

const _perforation = 'M44 21v2M44 26v2M44 31v2M44 36v2M44 41v2';
const _ticket = 'M8 18H56V27A5 5 0 0 0 56 37V46H8V37A5 5 0 0 0 8 27Z';
const _ticketStub = 'M44 18H56V27A5 5 0 0 0 56 37V46H44Z';
const _ticketTop = 'M8 18H44V22H8Z';

/// Bilet çizimleri: gövde, kopça, üst şerit renkleri.
const _tickets = <String, (String, String, String)>{
  'star': ('#7B3F98', '#5E2D77', '#B48BC9'),
  'museum': ('#B9802F', '#946422', '#E2B46F'),
  'music': ('#E0567A', '#C2416A', '#F29AB2'),
  'trophy': ('#4E9F3D', '#3A7C2D', '#93CC85'),
  'waves': ('#3E8FD0', '#2B6FA8', '#86BDE9'),
  'campfire': ('#E07A2E', '#B85F1E', '#F2B27F'),
  'mountain': ('#3FA796', '#2C8070', '#7FCFC0'),
};

/// Ürün çizimleri (tuvaldeki P2 çizimleriyle aynı).
const _drawings = <String, _Drawing>{
  'paw': _Drawing(
    [_Layer(_ticket, '#3FA796'), _Layer(_ticketStub, '#2C8070'), _Layer(_ticketTop, '#7FCFC0')],
    '${_perforation}M26 38c-2.6 0-4.2-1.1-4.2-2.7 0-1.9 2-3.8 4.2-3.8s4.2 1.9 4.2 3.8c0 1.6-1.6 2.7-4.2 2.7zM20.6 30.6h.01M23.6 27h.01M28.4 27h.01M31.4 30.6h.01',
    '#FFFFFF',
  ),
  'cable': _Drawing(
    [_Layer(_ticket, '#3E8FD0'), _Layer(_ticketStub, '#2B6FA8'), _Layer(_ticketTop, '#86BDE9')],
    '${_perforation}M14 23l24 5M26 25.5V29M21 29h10a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H21a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2zM22 32h3M27 32h3',
    '#FFFFFF',
  ),
  'boat': _Drawing(
    [_Layer(_ticket, '#2D5D9F'), _Layer(_ticketStub, '#21467A'), _Layer(_ticketTop, '#6E98D1')],
    '${_perforation}M16 33l2.5 5h15l2.5-5zM19 33v-4h14v4M23 29v-3h6v3M16 41.5c2 1 4 1 6 0s4-1 6 0 4 1 6 0',
    '#FFFFFF',
  ),
  'cup': _Drawing(
    [
      _Layer('M10 50a22 5 0 1 0 44 0a22 5 0 1 0 -44 0z', '#E9DCCB'),
      _Layer('M18 26h26v10a13 13 0 0 1-26 0z', '#FFFFFF'),
      _Layer('M31 26h13v10a13 13 0 0 1-13 13z', '#EADFD3'),
    ],
    'M44 30h3a5 5 0 0 1 0 10h-4.5M25 12c0 3 3 3 3 6M34 10c0 3 3 3 3 6',
    '#9A6A48',
  ),
  'lunch': _Drawing(
    [
      _Layer('M6 40a26 10 0 1 0 52 0a26 10 0 1 0 -52 0z', '#FFFFFF'),
      _Layer('M15 40a17 5.5 0 1 0 34 0a17 5.5 0 1 0 -34 0z', '#ECE6DF'),
      _Layer('M19 39c1-9 25-9 26 0c-6 2-20 2-26 0z', '#B8562F'),
    ],
    'M27 20c0 2.5 2 2.5 2 5M35 18c0 2.5 2 2.5 2 5',
    '#BFA898',
  ),
  'suitcase': _Drawing(
    [
      _Layer('M16 18h32a4 4 0 0 1 4 4v26a4 4 0 0 1-4 4H16a4 4 0 0 1-4-4V22a4 4 0 0 1 4-4z', '#E0567A'),
      _Layer('M40 18h8a4 4 0 0 1 4 4v26a4 4 0 0 1-4 4h-8z', '#C2416A'),
      _Layer('M25 10h14v8h-3.5v-4.5h-7V18H25z', '#3B3548'),
    ],
    'M24 24v22M32 24v22M18 52v4M46 52v4',
    '#8E2A4C',
  ),
  'speaker': _Drawing(
    [
      _Layer('M18 12h28a5 5 0 0 1 5 5v32a5 5 0 0 1-5 5H18a5 5 0 0 1-5-5V17a5 5 0 0 1 5-5z', '#4B4F63'),
      _Layer('M21 36a11 11 0 1 0 22 0a11 11 0 1 0 -22 0z', '#2E3142'),
      _Layer('M28 36a4 4 0 1 0 8 0a4 4 0 1 0 -8 0z', '#8D93AD'),
    ],
    'M28 20h8',
    '#8D93AD',
  ),
  'headphones': _Drawing(
    [
      _Layer('M12 36v-4a20 20 0 0 1 40 0v4h-5v-4a15 15 0 0 0-30 0v4z', '#2E3142'),
      _Layer('M9 34h11v17h-6a5 5 0 0 1-5-5z', '#6E0B75'),
      _Layer('M44 34h11v12a5 5 0 0 1-5 5h-6z', '#6E0B75'),
    ],
    'M20 37v11M44 37v11',
    '#C99BCB',
  ),
  'battery': _Drawing(
    [
      _Layer('M20 8h24a5 5 0 0 1 5 5v38a5 5 0 0 1-5 5H20a5 5 0 0 1-5-5V13a5 5 0 0 1 5-5z', '#5A6075'),
      _Layer('M38 8h6a5 5 0 0 1 5 5v38a5 5 0 0 1-5 5h-6z', '#474C5E'),
      _Layer('M34 18l-9 14h7l-2 12 9-16h-7z', '#F5A800'),
    ],
    'M25 50h2M30 50h2M35 50h2',
    '#8EE3A6',
  ),
  'thermos': _Drawing(
    [
      _Layer('M22 18h20v34a4 4 0 0 1-4 4H26a4 4 0 0 1-4-4z', '#3E8E6E'),
      _Layer('M24 7h16a1 1 0 0 1 1 1v10H23V8a1 1 0 0 1 1-1z', '#2E3142'),
      _Layer('M35 18h7v34a4 4 0 0 1-4 4h-3z', '#2F7357'),
    ],
    'M22 26h20M42 24h3a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-3',
    '#2E3142',
  ),
  'watch': _Drawing(
    [
      _Layer('M24 4h16l2 16H22zM22 44h20l-2 16H24z', '#3B3548'),
      _Layer('M18 19h28a5 5 0 0 1 5 5v16a5 5 0 0 1-5 5H18a5 5 0 0 1-5-5V24a5 5 0 0 1 5-5z', '#A6ACC2'),
      _Layer('M21 23h22a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H21a2 2 0 0 1-2-2V25a2 2 0 0 1 2-2z', '#1E1B2E'),
    ],
    'M32 27v5l3.5 3.5',
    '#7FE0D2',
  ),
  'drive': _Drawing(
    [
      _Layer('M14 16h36a4 4 0 0 1 4 4v24a4 4 0 0 1-4 4H14a4 4 0 0 1-4-4V20a4 4 0 0 1 4-4z', '#6C7389'),
      _Layer('M17 22h20v12H17z', '#F5A800'),
      _Layer('M10 40h44v4a4 4 0 0 1-4 4H14a4 4 0 0 1-4-4z', '#555B70'),
    ],
    'M42 24h7M42 28h7M20 26h10M20 30h6',
    '#2E3142',
  ),
  'keyboard': _Drawing(
    [
      _Layer('M6 29h34a3 3 0 0 1 3 3v13a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3V32a3 3 0 0 1 3-3z', '#2E3142'),
      _Layer('M52 25a7 7 0 0 1 7 7v9a7 7 0 0 1-14 0v-9a7 7 0 0 1 7-7z', '#3B3548'),
      _Layer('M7 33h5v4H7zM14 33h5v4h-5zM21 33h5v4h-5zM28 33h5v4h-5zM35 33h4v4h-4zM7 40h32v4H7z', '#5E6480'),
    ],
    'M52 29v5M52 25c0-6-5-9-11-9',
    '#C28CF0',
  ),
  'camera': _Drawing(
    [
      _Layer('M11 16h42a5 5 0 0 1 5 5v26a5 5 0 0 1-5 5H11a5 5 0 0 1-5-5V21a5 5 0 0 1 5-5z', '#F2C6D4'),
      _Layer('M21 34a11 11 0 1 0 22 0a11 11 0 1 0 -22 0z', '#3B3548'),
      _Layer('M26.5 34a5.5 5.5 0 1 0 11 0a5.5 5.5 0 1 0 -11 0z', '#9CC9E8'),
    ],
    'M44 22h6M12 22h5',
    '#B9798F',
  ),
  'coffee': _Drawing(
    [
      _Layer('M19 7h26a5 5 0 0 1 5 5v44H14V12a5 5 0 0 1 5-5z', '#3B3548'),
      _Layer('M19 25h26v22H19z', '#1E1B2E'),
      _Layer('M26 37h12v5a4 4 0 0 1-4 4h-4a4 4 0 0 1-4-4z', '#FFFFFF'),
    ],
    'M32 25v7M21 15h5M30 15h5',
    '#A6ACC2',
  ),
  'tablet': _Drawing(
    [
      _Layer('M15 6h34a5 5 0 0 1 5 5v42a5 5 0 0 1-5 5H15a5 5 0 0 1-5-5V11a5 5 0 0 1 5-5z', '#A6ACC2'),
      _Layer('M14 11h36v38H14z', '#2B2F44'),
      _Layer('M14 11h22L14 33z', '#FFFFFF', .14),
    ],
    'M29 53.5h6',
    '#6C7389',
  ),
  'drone': _Drawing(
    [
      _Layer('M24 27h16a5 5 0 0 1 5 5v4a5 5 0 0 1-5 5H24a5 5 0 0 1-5-5v-4a5 5 0 0 1 5-5z', '#4B4F63'),
      _Layer(
        'M3 17a10 3 0 1 0 20 0a10 3 0 1 0 -20 0zM41 17a10 3 0 1 0 20 0a10 3 0 1 0 -20 0zM3 49a10 3 0 1 0 20 0a10 3 0 1 0 -20 0zM41 49a10 3 0 1 0 20 0a10 3 0 1 0 -20 0z',
        '#4B4F63',
        .28,
      ),
      _Layer('M29 41h6v4h-6z', '#1E1B2E'),
    ],
    'M23 30L13 17M41 30l10-13M23 38L13 49M41 38l10 11',
    '#4B4F63',
  ),
  'dryer': _Drawing(
    [
      _Layer('M20 12h26a9 9 0 0 1 0 18H20a9 9 0 0 1 0-18z', '#A0306E'),
      _Layer('M21 28h9l-2.5 28h-4z', '#5B6070'),
      _Layer('M46 12a9 9 0 0 1 0 18z', '#6E2050'),
    ],
    'M58 16h4M58 21h5M58 26h4',
    '#A6ACC2',
  ),
  'game': _Drawing(
    [
      _Layer(
        'M19 21h26a12 12 0 0 1 11.6 15.1l-2.6 9.3a5 5 0 0 1-8.8 1.8L40 41H24l-5.2 6.2a5 5 0 0 1-8.8-1.8l-2.6-9.3A12 12 0 0 1 19 21z',
        '#2E3142',
      ),
      _Layer('M26 24h12v8H26z', '#4B4F63'),
      _Layer('M21 37a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0 -7 0zM36 37a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0 -7 0z', '#8D93AD'),
    ],
    'M14 30h6M17 27v6M45 27h.01M49 30.5h.01M45 34h.01M41 30.5h.01',
    '#C9CDDA',
  ),
  'plane': _Drawing(
    [
      _Layer('M6 32c0-2.2 2.4-4 6-4h36c5 0 10 1.8 10 4s-5 4-10 4H12c-3.6 0-6-1.8-6-4z', '#3E8FD0'),
      _Layer('M26 29l10-15h5l-4 15zM26 35l10 15h5l-4-15z', '#2B6FA8'),
      _Layer('M8 29l-3-9h4l7 8zM8 35l-3 9h4l7-8z', '#E0567A'),
    ],
    'M37 31h.01M41 31h.01M45 31h.01M49 31h.01',
    '#FFFFFF',
  ),
  'bag': _Drawing(
    [
      _Layer('M14 22h36l-3 32a3 3 0 0 1-3 3H20a3 3 0 0 1-3-3z', '#F5A800'),
      _Layer('M38 22h12l-3 32a3 3 0 0 1-3 3h-6z', '#D98F00'),
      _Layer('M24 34h16v9H24z', '#FFFFFF', .85),
    ],
    'M24 22v-4a8 8 0 0 1 16 0v4',
    '#6B4A00',
  ),
  'book': _Drawing(
    [
      _Layer('M14 12h32a4 4 0 0 1 4 4v38a2 2 0 0 1-2 2H18a4 4 0 0 1-4-4z', '#2D5D9F'),
      _Layer('M18 48h30v6H18a3 3 0 0 1 0-6z', '#FFFFFF'),
      _Layer('M14 12h6v38h-6z', '#21467A'),
    ],
    'M26 22h14M26 28h10',
    '#A9C3E8',
  ),
  'shirt': _Drawing(
    [
      _Layer('M22 10l-12 7 5 11 5-3v31h24V25l5 3 5-11-12-7c-1 4-5 6-10 6s-9-2-10-6z', '#3FA796'),
      _Layer('M32 16c5 0 9-2 10-6l12 7-5 11-5-3v31H32z', '#2C8070'),
      _Layer('M26 10c1 3 3 4 6 4s5-1 6-4z', '#1E6B5D'),
    ],
    'M36 28h6v6h-6z',
    '#7FCFC0',
  ),
  'cap': _Drawing(
    [
      _Layer('M16 31v10c0 4 7 8 16 8s16-4 16-8V31l-16 7z', '#3B3548'),
      _Layer('M32 12L4 24l28 12 28-12z', '#2E3142'),
      _Layer('M32 12l28 12-28 4z', '#4B4F63'),
    ],
    'M56 25v14M56 39l-2 5h4z',
    '#F5A800',
  ),
  'lang': _Drawing(
    [
      _Layer('M10 12h32a5 5 0 0 1 5 5v16a5 5 0 0 1-5 5H24l-8 7v-7h-6a5 5 0 0 1-5-5V17a5 5 0 0 1 5-5z', '#6E0B75'),
      _Layer('M30 30h20a5 5 0 0 1 5 5v10a5 5 0 0 1-5 5h-2v6l-7-6H30a5 5 0 0 1-5-5V35a5 5 0 0 1 5-5z', '#F5A800'),
      _Layer('M12 16h8v3h-8z', '#FFFFFF', .2),
    ],
    'M14 21h20M14 27h14M33 40h14',
    '#FFFFFF',
  ),
  'gift': _Drawing(
    [
      _Layer('M14 30h36v22a3 3 0 0 1-3 3H17a3 3 0 0 1-3-3z', '#E0567A'),
      _Layer('M11 22h42a2 2 0 0 1 2 2v6H9v-6a2 2 0 0 1 2-2z', '#C2416A'),
      _Layer('M29 22h6v33h-6z', '#F5A800'),
    ],
    'M32 22c-3-6-11-8-11-3s8 3 11 3zM32 22c3-6 11-8 11-3s-8 3-11 3z',
    '#F5A800',
  ),
};

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_theme.dart';
import '../../widgets/game_icons.dart';
import '../data/landmarks.dart';

/// Kartın küçük ikonu (24×24; "Nasıl oynanır?" adımında).
String landmarkIcon(LandmarkKind kind) => switch (kind) {
  LandmarkKind.mosque => GameIcons.symbols[3],
  LandmarkKind.han => 'M3 21V9l9-6 9 6v12M3 21h18M9 21v-6h6v6M7 11h2M15 11h2',
  LandmarkKind.tower => 'M8 21V7l4-4 4 4v14M6 21h12M12 9a2 2 0 1 0 0 4 2 2 0 1 0 0-4z',
  LandmarkKind.monument => 'M10 21V8l2-5 2 5v13M7 21h10M8 17h8',
  LandmarkKind.culture || LandmarkKind.museum => 'M3 9l9-5 9 5M4 9h16M5 9v9M9.5 9v9M14.5 9v9M19 9v9M3 21h18M4 18h16',
  LandmarkKind.factory => 'M3 21V11l5 3v-3l5 3V7l8-3v17zM3 21h18M17 9v2',
  LandmarkKind.park => 'M12 21v-6M12 15a5 5 0 0 0 5-5 5 5 0 0 0-5-7 5 5 0 0 0-5 7 5 5 0 0 0 5 5zM8 21h8',
  LandmarkKind.cableCar => GameIcons.symbols[4],
  LandmarkKind.rail =>
    'M6 4h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM4 11h16M8 18l-2 3M16 18l2 3M8 15h.01M16 15h.01',
  LandmarkKind.stadium => 'M3 10c0-2.8 4-5 9-5s9 2.2 9 5v4c0 2.8-4 5-9 5s-9-2.2-9-5zM3 10c0 2.8 4 5 9 5s9-2.2 9-5',
  LandmarkKind.bridge => 'M2 8h20M4 8v11M20 8v11M4 19a4 5 0 0 1 8 0M12 19a4 5 0 0 1 8 0M2 21h20',
  LandmarkKind.bath => 'M3 21h18M5 21v-7h14v7M6 14a6 5 0 0 1 12 0M10 21v-3a2 2 0 0 1 4 0v3M9 7q1.5-1.5 0-3M15 7q1.5-1.5 0-3',
  LandmarkKind.church => 'M12 2v4M10 4h4M6 21V11l6-5 6 5v10M3 21h18M10 21v-4a2 2 0 0 1 4 0v4',
  LandmarkKind.civic => 'M4 21V7h16v14M3 21h18M4 7l2-3h12l2 3M8 10h2M14 10h2M8 14h2M14 14h2M11 21v-4h2v4',
};

/// Yapı türünün çizimi: pastel gökyüzü, yer ve koyu çizgili düz renkli yapı (uygulamanın çıkartma çizim dili).
/// Renkler temadan bağımsız karo renkleri (`tile1..6`, `paper`, `onTile`); koyu temada hafifçe karartılır.
///
/// Sahne 300×100; ana yapı ortanın biraz solunda durur (sağ altta yıl kutusu var), üstten ~20 birim kırpılabilir
/// ([BoxFit.cover], alta hizalı). Süs: ekran okuyucu okumaz.
class LandmarkArt extends StatelessWidget {
  const LandmarkArt({super.key, required this.kind, this.variant = 0, this.alignment = Alignment.bottomCenter});

  final LandmarkKind kind;

  /// Gökyüzü / yer renk çeşidi (aynı türden iki kart yan yana aynı görünmesin; ör. [landmarkArtVariant]).
  final int variant;

  /// Kırpılan sahnenin hizası (küçük kare önizlemede ortaya yakın).
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SvgPicture.string(landmarkScene(context.palette, kind, variant: variant), fit: BoxFit.cover, alignment: alignment),
    ),
  );
}

/// Yapının kalıcı renk çeşidi (kimliğinden; her açılışta aynı).
int landmarkArtVariant(String id) => id.codeUnits.fold(0, (a, b) => a + b) % 3;

/// Türün sahnesi (SVG). [variant] 0 türün kendi gökyüzü; 1 ve 2 öteki pastel gökyüzleri (yer gökyüzünden ayrı renkte).
String landmarkScene(AppPalette p, LandmarkKind kind, {int variant = 0}) {
  final c = _Colors(p);
  final (base, baseGround, body) = _scene(c, kind);
  final skies = [base, ...[c.t4, c.t6, c.t5].where((x) => x != base)];
  final sky = skies[variant % skies.length];
  final ground = sky == base ? baseGround : (sky == c.t5 ? c.t2 : c.t5);
  final dim = p.isDark ? '<rect width="300" height="100" fill="${p.night.hex}" fill-opacity=".2"/>' : '';
  return '<svg viewBox="0 0 300 100" xmlns="http://www.w3.org/2000/svg">'
      '<rect width="300" height="100" fill="$sky"/>'
      '<circle cx="30" cy="30" r="11" fill="${c.paper}" fill-opacity=".75"/>'
      '<path d="M206 34h34a7 7 0 0 0-9-8 10 10 0 0 0-18 1 7 7 0 0 0-7 7z" fill="${c.paper}" fill-opacity=".85"/>'
      '<g transform="translate(8 0)">$body</g>'
      '<path d="M0 86Q75 78 150 84T300 82V100H0z" fill="$ground"/>'
      '<path d="M0 86Q75 78 150 84T300 82" fill="none" ${c.s}/>'
      '$dim</svg>';
}

/// Sahne renkleri ve çizgi özelliği (`s`).
class _Colors {
  _Colors(AppPalette p)
    : ink = p.onTile.hex,
      paper = p.paper.hex,
      t1 = p.tile1.hex,
      t2 = p.tile2.hex,
      t3 = p.tile3.hex,
      t4 = p.tile4.hex,
      t5 = p.tile5.hex,
      t6 = p.tile6.hex;

  final String ink, paper, t1, t2, t3, t4, t5, t6;

  String get s => 'stroke="$ink" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round"';

  /// Kapı / pencere gibi koyu boşluklar.
  String get hole => 'fill="$ink" fill-opacity=".78"';
}

/// (gökyüzü, yer, yapı) — yapı 240 birimlik alanda, ortası x = 120.
(String, String, String) _scene(_Colors c, LandmarkKind kind) {
  final s = c.s;
  final p = c.paper;
  return switch (kind) {
    LandmarkKind.mosque => (
      c.t4,
      c.t5,
      '<rect x="70" y="66" width="16" height="22" fill="$p" $s/><path d="M70 66a8 7 0 0 1 16 0z" fill="${c.t3}" $s/>'
          '<rect x="154" y="66" width="16" height="22" fill="$p" $s/><path d="M154 66a8 7 0 0 1 16 0z" fill="${c.t3}" $s/>'
          '<rect x="86" y="56" width="68" height="32" fill="$p" $s/><path d="M92 56a28 24 0 0 1 56 0z" fill="${c.t3}" $s/>'
          '<path d="M120 32v-6" fill="none" $s/><circle cx="120" cy="24.5" r="2" fill="${c.ink}"/>'
          '<path d="M112 88V74a8 8 0 0 1 16 0v14z" ${c.hole}/>'
          '<path d="M96 74v-6a3.5 3.5 0 0 1 7 0v6zM137 74v-6a3.5 3.5 0 0 1 7 0v6z" ${c.hole}/>'
          '<rect x="180" y="40" width="9" height="48" fill="$p" $s/>'
          '<rect x="177" y="52" width="15" height="4" rx="1" fill="$p" $s/><path d="M179 40l5.5-16 5.5 16z" fill="${c.t3}" $s/>',
    ),
    LandmarkKind.han => (
      c.t4,
      c.t2,
      '<rect x="62" y="44" width="116" height="44" fill="${c.t6}" $s/>'
          '<path d="M70 44a6 5 0 0 1 12 0zM88 44a6 5 0 0 1 12 0zM140 44a6 5 0 0 1 12 0zM158 44a6 5 0 0 1 12 0z" '
          'fill="${c.t3}" $s/><path d="M108 44a12 10 0 0 1 24 0z" fill="${c.t3}" $s/><path d="M120 34v-5" fill="none" $s/>'
          '<path d="M70 62v-7a4 4 0 0 1 8 0v7zM88 62v-7a4 4 0 0 1 8 0v7zM106 62v-7a4 4 0 0 1 8 0v7zM126 62v-7a4 4 0 0 1 8 0v7z'
          'M144 62v-7a4 4 0 0 1 8 0v7zM162 62v-7a4 4 0 0 1 8 0v7z" ${c.hole}/><path d="M62 66h116" fill="none" $s/>'
          '<path d="M68 88V77a6 6 0 0 1 12 0v11zM86 88V77a6 6 0 0 1 12 0v11zM142 88V77a6 6 0 0 1 12 0v11z'
          'M160 88V77a6 6 0 0 1 12 0v11z" ${c.hole}/><path d="M110 88V75a10 10 0 0 1 20 0v13z" ${c.hole}/>',
    ),
    LandmarkKind.tower => (
      c.t6,
      c.t2,
      '<path d="M40 92Q120 64 200 92z" fill="${c.t5}" $s/>'
          '<path d="M66 86v-14M178 88v-14" fill="none" $s/><circle cx="66" cy="66" r="8" fill="${c.t2}" $s/>'
          '<circle cx="178" cy="68" r="7" fill="${c.t2}" $s/>'
          '<rect x="106" y="74" width="28" height="8" fill="$p" $s/><rect x="111" y="42" width="18" height="34" fill="$p" $s/>'
          '<rect x="107" y="56" width="26" height="4" rx="1" fill="$p" $s/>'
          '<circle cx="120" cy="49" r="5.5" fill="${c.t6}" $s/><path d="M120 49v-3.2M120 49h2.6" fill="none" $s/>'
          '<rect x="113" y="34" width="14" height="8" fill="$p" $s/><path d="M110 34l10-12 10 12z" fill="${c.t1}" $s/>'
          '<path d="M120 22v-4" fill="none" $s/><path d="M117 72v-5a3 3 0 0 1 6 0v5z" ${c.hole}/>',
    ),
    LandmarkKind.monument => (
      c.t6,
      c.t5,
      '<path d="M70 88v-16M172 88v-16" fill="none" $s/><circle cx="70" cy="64" r="9" fill="${c.t2}" $s/>'
          '<circle cx="172" cy="64" r="9" fill="${c.t2}" $s/>'
          '<rect x="90" y="84" width="60" height="8" fill="$p" $s/><rect x="98" y="76" width="44" height="8" fill="$p" $s/>'
          '<rect x="106" y="50" width="28" height="26" fill="$p" $s/><rect x="103" y="46" width="34" height="5" rx="1" fill="$p" $s/>'
          '<rect x="112" y="58" width="16" height="10" rx="1.5" fill="${c.t6}" $s/>'
          '<circle cx="120" cy="28" r="4.5" fill="${c.ink}"/><path d="M113 46l1.5-11q5.5-4 11 0l1.5 11z" fill="${c.ink}"/>',
    ),
    LandmarkKind.culture => (
      c.t5,
      c.t2,
      '<path d="M48 88V40" fill="none" $s/><path d="M48 40h16l-4 5 4 5H48z" fill="${c.t6}" $s/>'
          '<rect x="66" y="52" width="108" height="36" fill="$p" $s/><path d="M58 52Q120 30 182 52z" fill="${c.t1}" $s/>'
          '<rect x="76" y="60" width="88" height="22" fill="${c.t3}" $s/><path d="M98 60v22M120 60v22M142 60v22" fill="none" $s/>',
    ),
    LandmarkKind.museum => (
      c.t4,
      c.t5,
      '<rect x="78" y="82" width="84" height="6" fill="$p" $s/><rect x="84" y="76" width="72" height="6" fill="$p" $s/>'
          '<path d="M90 52h7v24h-7zM104 52h7v24h-7zM129 52h7v24h-7zM143 52h7v24h-7z" fill="$p" $s/>'
          '<path d="M114 76V60h12v16z" ${c.hole}/>'
          '<rect x="84" y="46" width="72" height="6" fill="$p" $s/><path d="M80 46l40-20 40 20z" fill="$p" $s/>'
          '<circle cx="120" cy="38" r="3.5" fill="${c.t6}" $s/>',
    ),
    LandmarkKind.factory => (
      c.t6,
      c.t2,
      '<rect x="60" y="52" width="100" height="36" fill="${c.t3}" $s/>'
          '<path d="M60 52l12.5-12v12l12.5-12v12l12.5-12v12l12.5-12v12l12.5-12v12l12.5-12v12l12.5-12v12l12.5-12v12z" '
          'fill="$p" $s/><path d="M68 60h12v10H68zM90 60h12v10H90zM134 60h12v10h-12z" fill="$p" $s/>'
          '<path d="M108 88V74h16v14z" ${c.hole}/>'
          '<rect x="170" y="30" width="11" height="58" fill="${c.t1}" $s/><path d="M170 38h11" fill="none" $s/>'
          '<circle cx="178" cy="22" r="5" fill="$p" fill-opacity=".9"/><circle cx="188" cy="16" r="6.5" fill="$p" fill-opacity=".9"/>'
          '<circle cx="201" cy="12" r="5.5" fill="$p" fill-opacity=".9"/>',
    ),
    LandmarkKind.park => (
      c.t6,
      c.t5,
      '<path d="M14 88L80 30l30 26 24-18 76 50z" fill="${c.t3}" $s/>'
          '<path d="M72 37L80 30l8 7-4 3-4-3-4 3z" fill="$p" $s/><path d="M126 44l8-6 8 5.3-4 3-4-2.6-4 3z" fill="$p" $s/>'
          '<path d="M50 88v-6M170 90v-6M186 90v-5" fill="none" $s/>'
          '<path d="M42 82l8-20 8 20zM162 84l8-18 8 18zM179 85l7-15 7 15z" fill="${c.t2}" $s/>',
    ),
    LandmarkKind.cableCar => (
      c.t4,
      c.t2,
      '<path d="M96 90L184 26l66 64z" fill="${c.t5}" $s/><path d="M176 31.8l8-5.8 8 7.8-4 2.4-4-3-4 3z" fill="$p" $s/>'
          '<path d="M52 88l5-28 5 28M50 61h14" fill="none" $s/>'
          '<path d="M-10 76.5L250 11.5" fill="none" stroke="${c.ink}" stroke-width="1.3"/>'
          '<path d="M118 44.5v9" fill="none" $s/><rect x="104" y="53.5" width="28" height="21" rx="5" fill="${c.t1}" $s/>'
          '<rect x="108" y="57.5" width="20" height="8" rx="2" fill="$p" $s/>',
    ),
    LandmarkKind.rail => (
      c.t6,
      c.t5,
      '<path d="M-10 26H300" fill="none" stroke="${c.ink}" stroke-width="1.1"/><path d="M36 88V22M36 26h14" fill="none" $s/>'
          '<path d="M110 38l7-6-7-6-7 6z" fill="none" $s/>'
          '<path d="M56 76V46q0-8 8-8h100q14 0 20 13l4 9v16z" fill="$p"/><path d="M56 64h132v5H56z" fill="${c.t1}"/>'
          '<path d="M56 76V46q0-8 8-8h100q14 0 20 13l4 9v16z" fill="none" $s/>'
          '<path d="M66 44h18v12H66zM90 44h18v12H90zM114 44h18v12h-18zM138 44h16v12h-16z" fill="${c.t3}" $s/>'
          '<path d="M162 44h4q11 0 15 10v2h-19z" fill="${c.t3}" $s/>'
          '<circle cx="72" cy="77" r="3.5" fill="${c.ink}"/><circle cx="88" cy="77" r="3.5" fill="${c.ink}"/>'
          '<circle cx="152" cy="77" r="3.5" fill="${c.ink}"/><circle cx="168" cy="77" r="3.5" fill="${c.ink}"/>',
    ),
    LandmarkKind.stadium => (
      c.t4,
      c.t5,
      '<path d="M30 88V42M210 88V42" fill="none" $s/><path d="M23 36h14v7H23zM203 36h14v7h-14z" fill="${c.t6}" $s/>'
          '<path d="M44 86Q44 52 120 50Q196 52 196 86z" fill="${c.t2}" $s/><path d="M52 64Q120 50 188 64" fill="none" $s/>'
          '<path d="M72 82V62M94 84V57M120 84V55M146 84V57M168 82V62" fill="none" stroke="${c.ink}" stroke-opacity=".45" '
          'stroke-width="1.6"/>'
          '<circle cx="62" cy="56" r="6.5" fill="${c.t2}" $s/><circle cx="78" cy="51.5" r="6.5" fill="${c.t2}" $s/>'
          '<circle cx="63" cy="55" r="2.4" fill="${c.ink}"/><circle cx="79" cy="50.5" r="2.4" fill="${c.ink}"/>'
          '<path d="M50 74l3.5 4 3.5-4 3.5 4 3.5-4 3.5 4 3.5-4" fill="$p" $s/>',
    ),
    // Taş kemer köprü: üç göz, korkuluk, iki yanda ağaç.
    LandmarkKind.bridge => (
      c.t4,
      c.t2,
      '<path d="M30 88v-14M210 88v-14" fill="none" $s/><circle cx="30" cy="66" r="8" fill="${c.t2}" $s/>'
          '<circle cx="210" cy="68" r="7" fill="${c.t2}" $s/>'
          '<path d="M56 88V56H184V88H176A16 14 0 0 0 144 88H136A16 18 0 0 0 104 88H96A16 14 0 0 0 64 88Z" fill="$p" $s/>'
          '<rect x="52" y="50" width="136" height="6" rx="1" fill="${c.t3}" $s/>'
          '<path d="M100 56v6M140 56v6M78 56v4M162 56v4" fill="none" stroke="${c.ink}" stroke-opacity=".45" stroke-width="1.6"/>',
    ),
    // Hamam: biri büyük üç kubbe (büyükte ışık delikleri), kapı, pencereler, buhar.
    LandmarkKind.bath => (
      c.t5,
      c.t2,
      '<rect x="66" y="62" width="108" height="26" fill="$p" $s/>'
          '<path d="M70 62a22 18 0 0 1 44 0z" fill="${c.t3}" $s/><path d="M92 44v-5" fill="none" $s/>'
          '<path d="M120 62a12 10 0 0 1 24 0zM146 62a12 10 0 0 1 24 0z" fill="${c.t3}" $s/>'
          '<circle cx="84" cy="55" r="1.8" fill="$p"/><circle cx="92" cy="51" r="1.8" fill="$p"/><circle cx="100" cy="55" r="1.8" fill="$p"/>'
          '<path d="M86 88V76a6 6 0 0 1 12 0v12z" ${c.hole}/>'
          '<path d="M126 80v-6a3 3 0 0 1 6 0v6zM152 80v-6a3 3 0 0 1 6 0v6z" ${c.hole}/>'
          '<path d="M154 46q-4-4 0-8t0-8M164 48q-4-4 0-8t0-8" fill="none" stroke="${c.ink}" stroke-opacity=".45" '
          'stroke-width="1.6" stroke-linecap="round"/>',
    ),
    // Kilise: üçgen alınlıklı nef, yuvarlak pencere, yanda haçlı çan kulesi.
    LandmarkKind.church => (
      c.t6,
      c.t5,
      '<path d="M44 88v-14" fill="none" $s/><circle cx="44" cy="66" r="8" fill="${c.t2}" $s/>'
          '<rect x="72" y="56" width="72" height="32" fill="$p" $s/><path d="M68 56l40-22 40 22z" fill="${c.t1}" $s/>'
          '<circle cx="108" cy="47" r="4" fill="${c.t6}" $s/>'
          '<path d="M100 88V76a8 8 0 0 1 16 0v12z" ${c.hole}/>'
          '<path d="M80 74v-8a4 4 0 0 1 8 0v8zM128 74v-8a4 4 0 0 1 8 0v8z" ${c.hole}/>'
          '<rect x="152" y="40" width="20" height="48" fill="$p" $s/><path d="M150 40l12-14 12 14z" fill="${c.t1}" $s/>'
          '<path d="M157 56v-6a5 5 0 0 1 10 0v6z" ${c.hole}/><path d="M162 26v-10M158 20h8" fill="none" $s/>',
    ),
    // Kamu binası (okul, otel, hastane): iki katlı, ortası alınlıklı ve bayraklı, sıra pencereler.
    LandmarkKind.civic => (
      c.t5,
      c.t2,
      '<rect x="60" y="48" width="120" height="40" fill="$p" $s/>'
          '<rect x="58" y="44" width="124" height="4" rx="1" fill="${c.t3}" $s/>'
          '<rect x="100" y="40" width="40" height="48" fill="$p" $s/><path d="M96 40l24-14 24 14z" fill="${c.t3}" $s/>'
          '<path d="M66 54h8v8h-8zM80 54h8v8h-8zM152 54h8v8h-8zM166 54h8v8h-8z'
          'M66 70h8v8h-8zM80 70h8v8h-8zM152 70h8v8h-8zM166 70h8v8h-8z" fill="${c.t6}" $s/>'
          '<path d="M114 62v-6a6 6 0 0 1 12 0v6z" fill="${c.t6}" $s/>'
          '<path d="M112 88V76a8 8 0 0 1 16 0v12z" ${c.hole}/>'
          '<path d="M120 26v-12" fill="none" $s/><path d="M120 14h12l-3 3.5 3 3.5h-12z" fill="${c.t1}" $s/>',
    ),
  };
}

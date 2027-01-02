import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import '../../../core/theme/brand_colors.dart';
import '../strip_path.dart';
import 'strip_art_data.g.dart';

/// Motifin parçası. [detail] → `detay` rengi, değilse `govde`. [stroke] doluysa çizgi, değilse dolgu.
class StripShape {
  StripShape(this.shape, {required this.detail, this.stroke});

  final StripPath shape;
  final bool detail;
  final double? stroke;
}

/// Yan alandaki motifin yeri; [swap]: gövde ve detay renkleri yer değiştirir.
typedef StripSpot = ({Offset center, double scale, bool swap});

/// Noktalarla yazılan mahya. [lights] x, y çiftleri.
typedef StripMahya = ({String label, double width, double lightSize, Path minarets, Path ropes, Float32List lights});

/// Kutlama şeridinin çizim verisi (web reposunda üretilir; `tool/theme_strip/`). Parçalar ilk kullanımda çözülür.
class StripArt {
  StripArt._(this._json);

  static final instance = StripArt._(jsonDecode(stripArtJson) as Map<String, dynamic>);

  final Map<String, dynamic> _json;
  final _motifs = <String, List<StripShape>>{};
  final _mahya = <String, StripMahya>{};

  /// Küme olarak çizilen süsler.
  bool hasMotif(String ornament) => (_json['motifler'] as Map).containsKey(ornament);

  List<StripShape> motif(String ornament) => _motifs[ornament] ??= [
    for (final p in ((_json['motifler'] as Map)[ornament] as List).cast<Map<String, dynamic>>())
      StripShape(
        StripPath.parse(p['d'] as String),
        detail: p['renk'] == 'detay',
        stroke: (p['cizgi'] as num?)?.toDouble(),
      ),
  ];

  late final Size clusterSize = Size(_number('kume', 'genislik'), _number('kume', 'yukseklik'));
  late final List<StripSpot> clusterLeft = _spots('sol');
  late final List<StripSpot> clusterRight = _spots('sag');

  /// Ay yıldız: hilal ve yıldız tek path, yalnız bütün olarak ölçeklenir (ortak karar 0090).
  late final Path emblem = _crescentStar(_map('ayYildiz', 'amblem'));
  late final Rect emblemBox = () {
    final k = _map('ayYildiz', 'amblem')['kutu'] as Map<String, dynamic>;
    double n(String key) => (k[key] as num).toDouble();
    return Rect.fromLTWH(n('x'), n('y'), n('genislik'), n('yukseklik'));
  }();

  late final Size monumentSize = Size(_number('abide', 'genislik'), _number('abide', 'yukseklik'));
  late final double monumentHeight = _number('abide', 'seritteYukseklik');
  late final List<(Path, Color)> monument = [
    for (final part in const ['acik', 'golge'])
      (
        StripPath.parse((_json['abide'] as Map)[part] as String).path,
        BrandColors.parseHex(_map('abide', 'renkler')[part])!,
      ),
  ];

  /// Yarıya indirilmiş bayrak: gönder, topuz, bayrak, ay yıldız.
  static const flagSize = Size(56, 72);
  late final List<(Path, Color)> flag = [
    for (final p in ((_json['bayrak'] as Map)['parcalar'] as List).cast<Map<String, dynamic>>())
      (_flagPart(p), BrandColors.parseHex(p['fill'])!),
  ];

  static bool isMahyaTheme(String code) => code == 'ramazan-ayi' || code == 'ramazan-bayrami';

  StripMahya mahya(String code, {required bool wide}) {
    final size = wide ? 'genis' : 'dar';
    return _mahya['$code/$size'] ??= () {
      final m = (((_json['mahya'] as Map)['temalar'] as Map)[code] as Map)[size] as Map<String, dynamic>;
      final lights = (m['isiklar'] as List).cast<List<dynamic>>();
      return (
        label: m['etiket'] as String,
        width: (m['genislik'] as num).toDouble(),
        lightSize: (m['isikCapi'] as num).toDouble(),
        minarets: StripPath.parse(m['minareler'] as String).path,
        ropes: StripPath.parse(m['ipler'] as String).path,
        lights: Float32List.fromList([
          for (final l in lights) ...[(l[0] as num).toDouble(), (l[1] as num).toDouble()],
        ]),
      );
    }();
  }

  /// Hazır temanın katalog rengi (`ana`, `ikincil`, `vurgu`); bilinmeyen kodda null.
  Color? themeColor(String code, String key) => BrandColors.parseHex(((_json['temalar'] as Map)[code] as Map?)?[key]);

  Map<String, dynamic> _map(String a, String b) => (_json[a] as Map)[b] as Map<String, dynamic>;
  double _number(String a, String b) => ((_json[a] as Map)[b] as num).toDouble();

  List<StripSpot> _spots(String side) => [
    for (final s in ((_json['kume'] as Map)[side] as List).cast<Map<String, dynamic>>())
      (
        center: Offset((s['x'] as num).toDouble(), (s['y'] as num).toDouble()),
        scale: (s['olcek'] as num).toDouble(),
        swap: s['ters'] == true,
      ),
  ];

  static Path _crescentStar(Map<String, dynamic> m) =>
      Path()
        ..addPath(StripPath.parse(m['hilal'] as String).path, Offset.zero)
        ..addPath(StripPath.parse(m['yildiz'] as String).path, Offset.zero);

  static Path _flagPart(Map<String, dynamic> p) {
    double n(String key) => double.parse('${p[key]}');
    final path = switch (p['oge']) {
      'circle' => Path()..addOval(Rect.fromCircle(center: Offset(n('cx'), n('cy')), radius: n('r'))),
      'rect' => Path()..addRect(Rect.fromLTWH(n('x'), n('y'), n('width'), n('height'))),
      _ => StripPath.parse(p['d'] as String).path,
    };
    final move = RegExp(r'^translate\((\S+) (\S+)\)$').firstMatch('${p['transform'] ?? ''}');
    return move == null ? path : path.shift(Offset(double.parse(move[1]!), double.parse(move[2]!)));
  }
}

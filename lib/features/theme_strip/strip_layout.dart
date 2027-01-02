import '../../data/models/theme/theme_strip.dart';
import 'data/strip_art.dart';

enum StripKind {
  /// Yalnız bant görseli.
  band,

  /// Ramazan: sabit yazılı ışık dizisi.
  mahya,

  /// Süs ve / veya metin.
  content,

  /// Ne süs ne metin: ince renkli çizgi.
  line,
}

/// Temadan ne çizileceği (sözleşme §2; ilk uyan satır).
({StripKind kind, String? ornament}) stripPlan(ThemeStrip s) {
  if (s.bandImage != null) return (kind: StripKind.band, ornament: null);
  if (StripArt.isMahyaTheme(s.code)) return (kind: StripKind.mahya, ornament: null);
  final ornament = _ornament(s);
  final empty = ornament == null && s.title.isEmpty && s.subtitle.isEmpty;
  return (kind: empty ? StripKind.line : StripKind.content, ornament: ornament);
}

String? _ornament(ThemeStrip s) {
  final code = s.ornament;
  // Anma temasında yalnız bunlar; öteki süsler çizilmez.
  if (s.plain && !const {'abide', 'yarim-bayrak', 'defne'}.contains(code)) return null;
  final known = const {'ay-yildiz', 'abide', 'yarim-bayrak'}.contains(code) || StripArt.instance.hasMotif(code);
  return known ? code : null;
}

/// Ölçüler (sözleşme §3.1). Eşikler ekranın değil şeridin genişliğine bakar.
class StripMetrics {
  const StripMetrics(this.width, {this.effect = false});

  final double width;

  /// Temada efekt var: kapatma düğmesinin yeri baştan ayrılır, düğme kalkınca içerik kaymaz.
  final bool effect;

  static const minHeight = 72.0;

  /// Metinsiz ve süssüz şerit.
  double get lineHeight => effect ? 32 : 8;

  /// İki yanda süs varken düğme için her yana eklenen pay; sağ süs bu kadar içeride durur.
  double get gutter => effect ? 21 : 0;

  /// Dar şeritte metnin sağ boşluğu.
  double get textEnd => effect ? 30 : 14;

  bool get wide => width >= 640;

  double side({required bool hasText}) {
    if (wide) return width < 760 ? 104 : (width < 1000 ? 156 : 240);
    if (hasText) return 68;
    return width < 340 ? 104 : 156;
  }

  double get titleSize => wide ? 21 : (width < 340 ? 15 : 17);
  double get subtitleSize => wide ? 14 : 13;
  double get bandHeight => wide ? 40 : 32;
}

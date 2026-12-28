import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Satıra sarılan ama hiçbir sözcüğü harf ortasından bölmeyen metin ("Havuzla / r" olmaz).
///
/// En uzun sözcük bulunduğu genişliğe sığıyorsa düz [Text] gibidir. Sığmıyorsa (dar ekran, büyük yazı)
/// metin o sözcüğün sığdığı genişlikte dizilir ve orantılı küçültülür; en çok [minScale] kadar.
/// [maxLines] 1 ise ölçü sözcük değil satırın tamamıdır: satır sığmıyorsa önce küçülür, [minScale]'de de
/// sığmıyorsa "…" ile kısalır.
/// Çince ve Japonca boşluksuz yazılır, satır her harfte bölünebilir: orada birim sözcük değil tek harftir.
/// Satır sayısı, hizalama ve "…" davranışı [Text] ile aynıdır.
class UnbrokenText extends StatelessWidget {
  const UnbrokenText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.minScale = .6,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  /// Bundan küçük ölçekte de sığmayan sözcük yine bölünür (okunabilirlik sınırı).
  final double minScale;

  /// [text]'in bölünmeden ya da kesilmeden ([minScale]'e kadar küçülerek) sığdığı en dar genişlik: tek satırda
  /// satırın tamamının, değilse en uzun sözcüğün genişliği × [minScale]. Düzen kararı için (ör. sığmıyorsa alt satıra in).
  static double minWidthOf(BuildContext context, String text, {TextStyle? style, int? maxLines, double minScale = .6}) =>
      _measure(
        text,
        _effectiveStyle(context, style),
        MediaQuery.textScalerOf(context),
        Directionality.of(context),
        singleLine: maxLines == 1,
      ) *
      minScale;

  @override
  Widget build(BuildContext context) => _WordFit(
        text: data,
        style: _effectiveStyle(context, style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        minScale: minScale,
        singleLine: maxLines == 1,
        child: Text(data, style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow),
      );
}

/// [Text]'in kullanacağı stil: çevredeki [DefaultTextStyle] + erişilebilirlikte kalın yazı.
TextStyle _effectiveStyle(BuildContext context, TextStyle? style) {
  final effective = DefaultTextStyle.of(context).style.merge(style);
  return MediaQuery.boldTextOf(context) ? effective.merge(const TextStyle(fontWeight: FontWeight.bold)) : effective;
}

/// Bölünemeyen birimler: boşlukla ayrılan sözcükler ya da tek bir Çince/Japonca harf (ve tam genişlikte noktalama).
final _unit = RegExp(r'[\u2E80-\u9FFF\uF900-\uFAFF\uFF00-\uFFEF]|[^\s\u2E80-\u9FFF\uF900-\uFAFF\uFF00-\uFFEF]+');

/// Tek satırda metnin tamamının, değilse en uzun sözcüğün tek satırdaki genişliği.
double _measure(String text, TextStyle style, TextScaler scaler, TextDirection direction, {required bool singleLine}) {
  final painter = TextPainter(textDirection: direction, textScaler: scaler, maxLines: 1);
  var widest = 0.0;
  // Aynı birim (Çincede sık) bir kez ölçülür.
  for (final unit in singleLine ? [if (text.isNotEmpty) text] : {for (final m in _unit.allMatches(text)) m.group(0)!}) {
    painter
      ..text = TextSpan(text: unit, style: style)
      ..layout();
    widest = math.max(widest, painter.width);
  }
  painter.dispose();
  // Yarım piksellik ölçüm farkı sözcüğü yine bölmesin.
  return widest + .5;
}

class _WordFit extends SingleChildRenderObjectWidget {
  const _WordFit({
    required this.text,
    required this.style,
    required this.textScaler,
    required this.textDirection,
    required this.minScale,
    required this.singleLine,
    required super.child,
  });

  final String text;
  final TextStyle style;
  final TextScaler textScaler;
  final TextDirection textDirection;
  final double minScale;
  final bool singleLine;

  @override
  _RenderWordFit createRenderObject(BuildContext context) => _RenderWordFit(
        text: text,
        style: style,
        textScaler: textScaler,
        textDirection: textDirection,
        minScale: minScale,
        singleLine: singleLine,
      );

  @override
  void updateRenderObject(BuildContext context, _RenderWordFit renderObject) => renderObject
    ..text = text
    ..style = style
    ..textScaler = textScaler
    ..textDirection = textDirection
    ..minScale = minScale
    ..singleLine = singleLine;
}

class _RenderWordFit extends RenderProxyBox {
  _RenderWordFit({
    required String text,
    required TextStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
    required double minScale,
    required bool singleLine,
  })  : _text = text,
        _style = style,
        _textScaler = textScaler,
        _textDirection = textDirection,
        _minScale = minScale,
        _singleLine = singleLine;

  String _text;
  set text(String v) => _set(_text != v, () => _text = v);

  TextStyle _style;
  set style(TextStyle v) => _set(_style != v, () => _style = v);

  TextScaler _textScaler;
  set textScaler(TextScaler v) => _set(_textScaler != v, () => _textScaler = v);

  TextDirection _textDirection;
  set textDirection(TextDirection v) => _set(_textDirection != v, () => _textDirection = v);

  double _minScale;
  set minScale(double v) => _set(_minScale != v, () => _minScale = v);

  bool _singleLine;
  set singleLine(bool v) => _set(_singleLine != v, () => _singleLine = v);

  void _set(bool changed, VoidCallback apply) {
    if (!changed) return;
    apply();
    _widest = null;
    markNeedsLayout();
  }

  /// Sığması gereken birimin (tek satırda satırın, değilse en uzun sözcüğün) genişliği (önbellekli).
  double? _widest;
  double get _unitWidth =>
      _widest ??= _measure(_text, _style, _textScaler, _textDirection, singleLine: _singleLine);

  double _scaleFor(double maxWidth) {
    if (!maxWidth.isFinite || maxWidth <= 0) return 1;
    final widest = _unitWidth;
    return widest <= maxWidth ? 1 : math.max(_minScale, maxWidth / widest);
  }

  static BoxConstraints _inner(BoxConstraints c, double s) => BoxConstraints(
        minWidth: c.minWidth / s,
        maxWidth: c.maxWidth / s,
        minHeight: c.minHeight / s,
        maxHeight: c.maxHeight / s,
      );

  double _scale = 1;

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void performLayout() {
    final c = constraints;
    _scale = _scaleFor(c.maxWidth);
    if (_scale == 1) {
      child!.layout(c, parentUsesSize: true);
      size = child!.size;
    } else {
      child!.layout(_inner(c, _scale), parentUsesSize: true);
      size = c.constrain(child!.size * _scale);
    }
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final s = _scaleFor(constraints.maxWidth);
    if (s == 1) return child!.getDryLayout(constraints);
    return constraints.constrain(child!.getDryLayout(_inner(constraints, s)) * s);
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final s = _scaleFor(width);
    return child!.getMinIntrinsicHeight(width / s) * s;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    final s = _scaleFor(width);
    return child!.getMaxIntrinsicHeight(width / s) * s;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final d = child!.getDistanceToActualBaseline(baseline);
    return d == null ? null : d * _scale;
  }

  @override
  double? computeDryBaseline(covariant BoxConstraints constraints, TextBaseline baseline) {
    final s = _scaleFor(constraints.maxWidth);
    final d = child!.getDryBaseline(s == 1 ? constraints : _inner(constraints, s), baseline);
    return d == null ? null : d * s;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_scale != 1) transform.multiply(_transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_scale == 1) return super.hitTestChildren(result, position: position);
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child!.hitTest(result, position: position),
    );
  }
}

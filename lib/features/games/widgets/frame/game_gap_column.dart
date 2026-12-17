import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Alt alta dizilen tam genişlik parçalar; yüksekliği 0 çıkan parça boşluğuyla birlikte düşer.
///
/// [top] yalnız en az bir parça görünürse en üstte, [spacing] yalnız iki görünür parça arasında verilir; hiçbiri
/// görünmezse yüksekliği 0 olur. Görünüp görünmeyeceği ancak çizerken belli olan parça için (ör. oyun bugünün turunda
/// değilken `SizedBox.shrink` çizen `TourNextButton`). `Column` + `SizedBox(height: …)` boşluğu her zaman bırakır.
///
/// ```dart
/// next: GameGapColumn(
///   spacing: 10,
///   children: [const TourNextButton(gameId: GameIds.whereIsIt), AppButton.outline(label: …, onPressed: …)],
/// ),
/// ```
class GameGapColumn extends MultiChildRenderObjectWidget {
  const GameGapColumn({super.key, this.top = 0, this.spacing = 0, required super.children});

  /// İlk görünür parçanın üstündeki boşluk (hiçbiri görünmezse yok).
  final double top;

  /// İki görünür parça arasındaki boşluk.
  final double spacing;

  @override
  RenderBox createRenderObject(BuildContext context) => _RenderGameGapColumn(top: top, spacing: spacing);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderGameGapColumn)
    ..top = top
    ..spacing = spacing;
}

class _GameGapColumnParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderGameGapColumn extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _GameGapColumnParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _GameGapColumnParentData> {
  _RenderGameGapColumn({required double top, required double spacing}) : _top = top, _spacing = spacing;

  double _top;
  set top(double v) {
    if (v == _top) return;
    _top = v;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double v) {
    if (v == _spacing) return;
    _spacing = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GameGapColumnParentData) child.parentData = _GameGapColumnParentData();
  }

  /// Görünür parçaların yükseklikleri → boşluklarla toplam yükseklik.
  double _stack(Iterable<double> heights) {
    var y = 0.0;
    var any = false;
    for (final h in heights.where((h) => h > 0)) {
      y += (any ? _spacing : _top) + h;
      any = true;
    }
    return y;
  }

  Iterable<RenderBox> get _children sync* {
    for (var c = firstChild; c != null; c = childAfter(c)) {
      yield c;
    }
  }

  BoxConstraints _inner(BoxConstraints c) => c.hasBoundedWidth ? BoxConstraints.tightFor(width: c.maxWidth) : const BoxConstraints();

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final sizes = [for (final c in _children) c.getDryLayout(_inner(constraints))];
    final width = sizes.fold(0.0, (w, s) => math.max(w, s.width));
    return constraints.constrain(Size(width, _stack(sizes.map((s) => s.height))));
  }

  @override
  void performLayout() {
    final inner = _inner(constraints);
    var y = 0.0;
    var any = false;
    var width = 0.0;
    for (final c in _children) {
      c.layout(inner, parentUsesSize: true);
      final h = c.size.height;
      if (h > 0) {
        y += any ? _spacing : _top;
        any = true;
      }
      (c.parentData! as _GameGapColumnParentData).offset = Offset(0, y);
      y += h;
      width = math.max(width, c.size.width);
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  double computeMinIntrinsicWidth(double height) => _children.fold(0.0, (w, c) => math.max(w, c.getMinIntrinsicWidth(double.infinity)));

  @override
  double computeMaxIntrinsicWidth(double height) => _children.fold(0.0, (w, c) => math.max(w, c.getMaxIntrinsicWidth(double.infinity)));

  @override
  double computeMinIntrinsicHeight(double width) => _stack(_children.map((c) => c.getMinIntrinsicHeight(width)));

  @override
  double computeMaxIntrinsicHeight(double width) => _stack(_children.map((c) => c.getMaxIntrinsicHeight(width)));

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => defaultComputeDistanceToFirstActualBaseline(baseline);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

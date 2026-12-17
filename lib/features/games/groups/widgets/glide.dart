import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/utils/haptics.dart' show MotionX;

/// [Glide] öğelerinin yerinin ölçüldüğü alan. Sayfa kaydırması ve bu alanın kendi yer değişimi kaymaya sayılmaz.
class GlideStage extends SingleChildRenderObjectWidget {
  const GlideStage({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGlideStage();
}

class _RenderGlideStage extends RenderProxyBox {}

/// Yeri değişen öğe eski yerinden yenisine kayarak gider (karıştırma, doğru grubun ilk sıraya toplanması, grup açılınca
/// kalan karoların kayması). Yerleşim hemen değişir; çizim görünen eski yerden başlar ve [duration]da yeni yere varır.
/// Kayarken dokunuş görünen yere gelir. "Hareketi azalt"ta kayma yok: öğe yeni yerinde belirir.
///
/// En yakın [GlideStage] içinde kullanılır. Sıra değişince öğe kendi yerini hatırlasın diye listede anahtarla
/// (ör. `ValueKey(kelime)`) verilmelidir.
class Glide extends StatefulWidget {
  const Glide({super.key, required this.child, this.duration = glideDuration, this.curve = Curves.easeOutCubic});

  /// Varsayılan kayma süresi.
  static const glideDuration = Duration(milliseconds: 280);

  final Widget child;
  final Duration duration;
  final Curve curve;

  @override
  State<Glide> createState() => _GlideState();
}

class _GlideState extends State<Glide> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration, value: 1);
  late final CurvedAnimation _t = CurvedAnimation(parent: _c, curve: widget.curve);

  /// Yer değişimi boyamada görülür; boyama sırasında animasyon başlatılamaz, kare bitince başlar.
  void _restart() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _c.forward(from: 0);
  });

  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _GlideBox(progress: _t, enabled: !context.reduceMotion, onMoved: _restart, child: widget.child);
}

class _GlideBox extends SingleChildRenderObjectWidget {
  const _GlideBox({required this.progress, required this.enabled, required this.onMoved, super.child});

  final Animation<double> progress;
  final bool enabled;
  final VoidCallback onMoved;

  @override
  _RenderGlide createRenderObject(BuildContext context) => _RenderGlide(progress, enabled, onMoved);

  @override
  void updateRenderObject(BuildContext context, _RenderGlide renderObject) => renderObject
    ..progress = progress
    ..enabled = enabled
    ..onMoved = onMoved;
}

class _RenderGlide extends RenderProxyBox {
  _RenderGlide(this._progress, this._enabled, this.onMoved);

  Animation<double> _progress;
  set progress(Animation<double> v) {
    if (identical(v, _progress)) return;
    if (attached) {
      _progress.removeListener(_tick);
      v.addListener(_tick);
    }
    _progress = v;
  }

  bool _enabled;
  set enabled(bool v) {
    if (v == _enabled) return;
    _enabled = v;
    if (!v) {
      _from = Offset.zero;
      _pending = false;
      markNeedsPaint();
    }
  }

  VoidCallback onMoved;

  /// Sahneye göre son yerleşim yeri.
  Offset? _last;

  /// Kaymanın başlangıcı (yeni yere göre). [_pending]: kayma bu karede başladı, animasyon henüz baştan alınmadı.
  Offset _from = Offset.zero;
  bool _pending = false;

  Offset get _shift => _pending ? _from : _from * (1 - _progress.value);

  void _tick() {
    _pending = false;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _progress.addListener(_tick);
  }

  @override
  void detach() {
    _progress.removeListener(_tick);
    super.detach();
  }

  RenderObject? get _stage {
    var p = parent;
    while (p != null && p is! _RenderGlideStage) {
      p = p.parent;
    }
    return p;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final stage = _stage;
    if (stage != null) {
      final pos = MatrixUtils.transformPoint(getTransformTo(stage), Offset.zero);
      final last = _last;
      if (_enabled && last != null && (pos - last).distanceSquared > .25) {
        // Görünen eski yerden (varsa süren kaymanın o anki yerinden) başla.
        _from = last + _shift - pos;
        _pending = true;
        onMoved();
      }
      _last = pos;
    }
    if (child != null) context.paintChild(child!, offset + _shift);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
    offset: _shift,
    position: position,
    hitTest: (result, transformed) => super.hitTest(result, position: transformed),
  );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final s = _shift;
    transform.translateByDouble(s.dx, s.dy, 0, 1);
  }
}

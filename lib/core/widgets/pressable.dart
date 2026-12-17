import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/haptics.dart';

/// Basılıyken küçülme: düğme / kart [regular] (%97), çip / ikon düğmesi [small] (%92).
enum PressScale { none, regular, small }

/// Dokununca titreşim: düğmede [light], seçimde (çip, sekme) [selection].
enum PressHaptic { none, light, selection }

/// Temadaki etkileşim kurallarını ([AppInteraction]) kendi çizdiğimiz bileşenlere uygulayan dokunma sarmalayıcısı.
///
/// Basılıyken küçülür, bırakınca yaylanarak geri gelir; üstüne durum örtüsü (basılı / fare üzerinde / odakta) çizer;
/// klavyeyle odaklanınca turkuaz halka gösterir ve Enter / Boşluk ile tetiklenir. "Hareketi azalt"ta (Kolay Mod dahil)
/// küçülmez, yalnız örtü görünür. [onTap] null → pasif (dokunulmaz, erişilebilirlikte "devre dışı").
///
/// Görünüm duruma göre değişecekse [builder] kullanın: `(context, states) => …` (`WidgetState.pressed` …).
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    this.child,
    this.builder,
    this.onLongPress,
    this.scale = PressScale.regular,
    this.haptic = PressHaptic.none,
    this.borderRadius,
    this.circle = false,
    this.overlay = true,
    this.overlayColor,
    this.selected,
    this.semanticLabel,
    this.toggled,
    this.checked,
    this.inMutuallyExclusiveGroup = false,
    this.expanded,
    this.semanticHint,
  }) : assert(child != null || builder != null);

  final VoidCallback? onTap, onLongPress;
  final Widget? child;
  final Widget Function(BuildContext context, Set<WidgetState> states)? builder;
  final PressScale scale;
  final PressHaptic haptic;

  /// Örtü ve odak halkasının biçimi: köşe yarıçapı ya da [circle].
  final BorderRadius? borderRadius;
  final bool circle;

  /// false → örtü çizilmez (bileşen basılı görünümünü [builder] ile kendisi verir); odak halkası yine çizilir.
  final bool overlay;

  /// Koyu dolgulu yüzeyde (ör. seçili çip) örtü rengi; varsayılan temadaki `overlayBase` (ink).
  final Color? overlayColor;

  /// null → seçilebilir öğe değil; true/false → erişilebilirlikte "seçili" bilgisi ve `WidgetState.selected`.
  final bool? selected;
  final String? semanticLabel;

  /// Erişilebilirlik durumları (WCAG 4.1.2) düğmenin kendi düğümünde: anahtar ([toggled]), onay kutusu / seçenek
  /// ([checked]; tek seçimli grupta [inMutuallyExclusiveGroup] → radyo), açılır bölüm ([expanded]). Pressable kendi
  /// düğümünü kurduğundan bunları dışarıdan `Semantics` ile sarmak işe yaramaz: buradan verin.
  final bool? toggled, checked, expanded;
  final bool inMutuallyExclusiveGroup;

  /// Dokununca ne olacağı, görünen metinden anlaşılmıyorsa (ör. "Yeniden başvur").
  final String? semanticHint;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  // Sınırsız: bırakırken yaylı eğri 0'ın altına iner → bileşen bir an %100'ün üstüne taşar.
  late final AnimationController _press = AnimationController.unbounded(vsync: this);
  final Set<WidgetState> _states = {};
  bool _focusRing = false;
  int _gen = 0;

  // Bırakma, bileşen ağaçtan kalkarken de (dokunma iptali) çağrılır: o an temaya bakılamaz, son değer saklanır.
  late AppInteraction _i;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _i = context.interaction;
  }

  bool get _enabled => widget.onTap != null;

  void _toggle(WidgetState s, bool on) {
    if (on ? _states.add(s) : _states.remove(s)) setState(() {});
  }

  void _down() {
    _gen++;
    _toggle(WidgetState.pressed, true);
    _press.animateTo(1, duration: _i.pressIn, curve: _i.pressInCurve);
  }

  /// Basma animasyonu bitmeden bırakılsa da (çok kısa dokunuş) önce sonuna kadar basar, sonra geri gelir.
  Future<void> _up() async {
    if (!mounted) return;
    final gen = _gen;
    final i = _i;
    final rest = 1 - _press.value.clamp(0.0, 1.0);
    if (rest > 0) {
      try {
        await _press.animateTo(1, duration: i.pressIn * rest, curve: i.pressInCurve).orCancel;
      } on TickerCanceled {
        return; // yeni basış başladı ya da bileşen kalktı
      }
    }
    if (!mounted || gen != _gen) return;
    _toggle(WidgetState.pressed, false);
    _press.animateTo(0, duration: i.pressOut, curve: i.pressOutCurve);
  }

  void _fire() {
    switch (widget.haptic) {
      case PressHaptic.none:
        break;
      case PressHaptic.light:
        Haptics.light();
      case PressHaptic.selection:
        Haptics.selection();
    }
    widget.onTap?.call();
  }

  @override
  void didUpdateWidget(Pressable old) {
    super.didUpdateWidget(old);
    if (!_enabled && _states.isNotEmpty) {
      _gen++;
      _states.clear();
      _press.value = 0;
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = _i;
    final states = {..._states, if (!_enabled) WidgetState.disabled, if (widget.selected ?? false) WidgetState.selected};
    final content = widget.builder?.call(context, states) ?? widget.child!;
    final target = context.reduceMotion
        ? 1.0
        : switch (widget.scale) {
            PressScale.none => 1.0,
            PressScale.regular => i.pressedScale,
            PressScale.small => i.pressedScaleSmall,
          };
    final hovered = _states.contains(WidgetState.hovered);
    final focused = _focusRing && _states.contains(WidgetState.focused);

    final painted = AnimatedBuilder(
      animation: _press,
      child: content,
      builder: (context, child) {
        final t = _press.value;
        final opacity = !widget.overlay
            ? 0.0
            : [i.pressedOpacity * t.clamp(0.0, 1.0), if (focused) i.focusOpacity, if (hovered) i.hoverOpacity].reduce(math.max);
        return Transform.scale(
          scale: 1 - (1 - target) * t,
          child: CustomPaint(
            foregroundPainter: _StatePainter(
              overlay: (widget.overlayColor ?? i.overlayBase).withValues(alpha: opacity),
              ring: focused ? i.focusRing : null,
              ringWidth: i.focusRingWidth,
              ringGap: i.focusRingGap,
              radius: widget.borderRadius ?? BorderRadius.zero,
              circle: widget.circle,
            ),
            child: child,
          ),
        );
      },
    );

    return Semantics(
      container: true,
      // Onay kutusu / seçenek / anahtar kendi rolüyle okunur, "düğme" olarak değil.
      button: widget.checked == null && widget.toggled == null,
      enabled: _enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      checked: widget.checked,
      inMutuallyExclusiveGroup: widget.inMutuallyExclusiveGroup ? true : null,
      expanded: widget.expanded,
      label: widget.semanticLabel,
      onTapHint: widget.semanticHint,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _down();
            _up();
            _fire();
            return null;
          }),
        },
        onShowHoverHighlight: (v) => _toggle(WidgetState.hovered, v),
        onFocusChange: (v) => _toggle(WidgetState.focused, v),
        onShowFocusHighlight: (v) => setState(() => _focusRing = v),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => _down() : null,
          onTapUp: _enabled ? (_) => _up() : null,
          onTapCancel: _enabled ? _up : null,
          onTap: _enabled ? _fire : null,
          onLongPress: _enabled ? widget.onLongPress : null,
          child: painted,
        ),
      ),
    );
  }
}

class _StatePainter extends CustomPainter {
  const _StatePainter({
    required this.overlay,
    required this.ring,
    required this.ringWidth,
    required this.ringGap,
    required this.radius,
    required this.circle,
  });

  final Color overlay;
  final Color? ring;
  final double ringWidth, ringGap;
  final BorderRadius radius;
  final bool circle;

  RRect _shape(Size size) {
    final rect = Offset.zero & size;
    return circle ? RRect.fromRectAndRadius(rect, Radius.circular(size.shortestSide / 2)) : radius.toRRect(rect);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shape(size);
    if (overlay.a > 0) canvas.drawRRect(shape, Paint()..color = overlay);
    if (ring != null) {
      canvas.drawRRect(
        shape.inflate(ringGap + ringWidth / 2),
        Paint()
          ..color = ring!
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringWidth,
      );
    }
  }

  @override
  bool shouldRepaint(_StatePainter old) =>
      old.overlay != overlay || old.ring != ring || old.radius != radius || old.circle != circle || old.ringWidth != ringWidth || old.ringGap != ringGap;
}

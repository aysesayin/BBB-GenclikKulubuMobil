import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../../core/utils/haptics.dart';

/// Cihaz eğimi (sensors_plus ivmeölçer) → −1…1 aralığında yumuşatılmış ofset.
/// Paralaks ve holografik parlama için. Hareketi azalt açıkken / sensör yoksa
/// her zaman [Offset.zero].
///
/// Eğim alt ağaca [ValueListenable] olarak verilir: sensör örneği (≈15 Hz) yalnız onu okuyan parçaları ([TiltShift],
/// [TiltBuilder]) günceller; sayfanın geri kalanı yeniden kurulmaz.
class TiltScope extends StatefulWidget {
  const TiltScope({super.key, required this.child, this.enabled = true});

  final Widget child;

  /// false → sensör dinlenmez, eğim sıfıra döner (ör. eğimi kullanan parça artık görünmüyor).
  final bool enabled;

  static final ValueNotifier<Offset> _none = ValueNotifier(Offset.zero);

  /// En yakın [TiltScope]'un eğimi; yoksa hep sıfır.
  static ValueListenable<Offset> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TiltInherited>()?.tilt ?? _none;

  @override
  State<TiltScope> createState() => _TiltScopeState();
}

class _TiltInherited extends InheritedWidget {
  const _TiltInherited({required this.tilt, required super.child});

  final ValueNotifier<Offset> tilt;

  @override
  bool updateShouldNotify(_TiltInherited old) => old.tilt != tilt;
}

class _TiltScopeState extends State<TiltScope> with WidgetsBindingObserver {
  StreamSubscription<AccelerometerEvent>? _sub;
  final _tilt = ValueNotifier(Offset.zero);

  /// sensors_plus arka planda ya da üstüne sayfa açılınca kendiliğinden durmaz: ivmeölçer yalnız uygulama önde,
  /// sayfa görünür (TickerMode açık) ve hareketi azalt kapalıyken dinlenir.
  bool _foreground = true;
  bool _visible = true;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = context.reduceMotion;
    _visible = TickerMode.of(context);
    _sync();
  }

  @override
  void didUpdateWidget(TiltScope old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    _sync();
  }

  void _sync() {
    if (widget.enabled && _foreground && _visible && !_reduceMotion) {
      _sub ??= _listen();
    } else {
      _sub?.cancel();
      _sub = null;
      if (_reduceMotion || !widget.enabled) _tilt.value = Offset.zero;
    }
  }

  StreamSubscription<AccelerometerEvent>? _listen() {
    try {
      return accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(
        (e) {
          final target = Offset((-e.x / 6).clamp(-1.0, 1.0), ((e.y - 6) / 6).clamp(-1.0, 1.0));
          final next = Offset.lerp(_tilt.value, target, .15)!;
          if (mounted && (next - _tilt.value).distance > .01) _tilt.value = next;
        },
        onError: (Object _) {},
        cancelOnError: true,
      );
    } on Object {
      return null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _tilt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _TiltInherited(tilt: _tilt, child: widget.child);
}

/// Çocuğunu eğimle [by] kadar kaydırır (tam eğimde). Yalnız kaydırma katmanı yeniden boyanır: çocuk ve sayfa yeniden
/// kurulmaz, yeniden çizilmez.
class TiltShift extends StatelessWidget {
  const TiltShift({super.key, required this.by, required this.child});

  final Offset by;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ValueListenableBuilder<Offset>(
          valueListenable: TiltScope.of(context),
          child: RepaintBoundary(child: child),
          builder: (_, t, child) => Transform.translate(offset: Offset(t.dx * by.dx, t.dy * by.dy), child: child),
        ),
      );
}

/// Eğimi kendi alt ağacına veren kısayol: [TiltScope] + yalnız [builder]'ı yeniden kuran dinleyici. Eğimi kullanan
/// parçanın etrafına koyun; sayfanın tamamını sarmayın.
class TiltBuilder extends StatelessWidget {
  const TiltBuilder({super.key, required this.builder, this.child, this.enabled = true});

  final Widget Function(BuildContext context, Offset tilt, Widget? child) builder;
  final Widget? child;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TiltScope(
        enabled: enabled,
        child: Builder(
          builder: (context) => ValueListenableBuilder<Offset>(
            valueListenable: TiltScope.of(context),
            builder: builder,
            child: child,
          ),
        ),
      );
}

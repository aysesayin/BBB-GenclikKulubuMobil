import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';

/// Yanlış cevapta kısa yatay sallanma: [trigger] her değiştiğinde bir kez sallanır (ilk çizimde sallanmaz).
///
/// Tetik olarak yanlışlarda değişen bir değer verin: hata sayısı, yanlış deneme sayacı … "Hareketi azalt" açıksa
/// (Kolay Mod dahil) hiç kıpırdamaz.
class GameShake extends StatefulWidget {
  const GameShake({
    super.key,
    required this.trigger,
    required this.child,
    this.distance = 8,
    this.duration = const Duration(milliseconds: 380),
  });

  final Object? trigger;
  final Widget child;

  /// En büyük yatay kayma (px); sallanma sönerek biter.
  final double distance;
  final Duration duration;

  @override
  State<GameShake> createState() => _GameShakeState();
}

class _GameShakeState extends State<GameShake> with SingleTickerProviderStateMixin {
  // initState'te kurulur: "hareketi azalt"ta build denetleyiciye hiç dokunmaz; tembel kurulsa ilk erişim dispose'ta
  // (bağlam artık geçersizken) olur ve ticker kurarken hata verirdi.
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: widget.duration);
  }

  @override
  void didUpdateWidget(GameShake old) {
    super.didUpdateWidget(old);
    _c.duration = widget.duration;
    if (old.trigger == widget.trigger) return;
    if (context.reduceMotion) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        // İki buçuk gidiş-geliş, yumuşakça sönerek (genlik (1 - t)^1,6); başta ve sonda tam yerinde.
        final dx = t <= 0 || t >= 1 ? 0.0 : math.sin(t * math.pi * 5) * widget.distance * math.pow(1 - t, 1.6).toDouble();
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Bir kez büyüyerek ve belirerek gelir (sonuç rozeti, açılan karo, ipucu). [delay] ile sıralı girişler kurulur;
/// [rise] verilirse aşağıdan o kadar piksel yükselerek gelir (sonuç ekranı parçaları).
///
/// Gecikme zamanlayıcı kurmaz (animasyonun içinde bekler): ekran erken kapanırsa geride iş kalmaz. Ekran okuyucu içeriği
/// baştan görür. "Hareketi azalt" açıksa içerik hemen son hâliyle çizilir.
class GamePopIn extends StatefulWidget {
  const GamePopIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 320),
    this.from = .85,
    this.rise = 0,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;

  /// Başlangıç ölçeği (1 = büyümeden yalnız belirir).
  final double from;

  /// Başlangıçta içeriğin kaç piksel aşağıda olduğu (0 = yerinde büyür).
  final double rise;

  /// Ölçeğin yaylı eğrisi: hızlı çıkar, hafifçe taşar, yumuşakça yerine oturur (easeOutBack'ten daha az sert).
  static const springCurve = Cubic(.34, 1.4, .64, 1);

  @override
  State<GamePopIn> createState() => _GamePopInState();
}

class _GamePopInState extends State<GamePopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.delay + widget.duration);
  late final CurvedAnimation _scaleCurve;
  late final Animation<double> _scale;
  late final CurvedAnimation _fade;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final total = (widget.delay + widget.duration).inMicroseconds;
    final begin = total == 0 ? 0.0 : widget.delay.inMicroseconds / total;
    _scaleCurve = CurvedAnimation(parent: _c, curve: Interval(begin, 1, curve: GamePopIn.springCurve));
    _scale = Tween<double>(begin: widget.from, end: 1).animate(_scaleCurve);
    _fade = CurvedAnimation(parent: _c, curve: Interval(begin, begin + (1 - begin) * .55, curve: Curves.easeOutCubic));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (context.reduceMotion) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _scaleCurve.dispose();
    _fade.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return widget.child;
    final scaled = ScaleTransition(scale: _scale, child: widget.child);
    return FadeTransition(
      opacity: _fade,
      alwaysIncludeSemantics: true,
      child: widget.rise == 0
          ? scaled
          : AnimatedBuilder(
              animation: _scaleCurve,
              child: scaled,
              // Yükselme ölçekle aynı eğride; taşma payı kırpılır (aşağı geri sekmez).
              builder: (context, child) =>
                  Transform.translate(offset: Offset(0, widget.rise * (1 - _scaleCurve.value.clamp(0.0, 1.0))), child: child),
            ),
    );
  }
}

/// İlk görünüşte 0'dan [value]'ya sayan sayı (sonuç ekranı istatistikleri). Değer sonradan değişirse eski değerden
/// yenisine sayar. Rakamlar tabular: sayarken genişlik oynamaz. Ekran okuyucu yalnız son değeri okur.
/// "Hareketi azalt" açıksa son değer hemen yazılır.
class GameCountUp extends StatefulWidget {
  const GameCountUp({
    super.key,
    required this.value,
    this.style,
    this.format,
    this.duration = AppDurations.countUp,
    this.textAlign,
  });

  final int value;
  final TextStyle? style;

  /// Sayının metni; verilmezse binlik ayraçlı ([Fmt.number]).
  final String Function(int)? format;
  final Duration duration;
  final TextAlign? textAlign;

  @override
  State<GameCountUp> createState() => _GameCountUpState();
}

class _GameCountUpState extends State<GameCountUp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  int _from = 0;
  bool _started = false;

  static const _tabular = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _run();
  }

  @override
  void didUpdateWidget(GameCountUp old) {
    super.didUpdateWidget(old);
    _c.duration = widget.duration;
    if (old.value == widget.value) return;
    _from = _shown(old.value);
    _run();
  }

  void _run() {
    if (context.reduceMotion) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  // Hızlı başlar, sona doğru uzun ve yumuşak yavaşlar: son rakamlar okunur.
  int _shown(int target) => (_from + (target - _from) * Curves.easeOutQuart.transform(_c.value)).round();

  String _text(int n) => widget.format?.call(n) ?? Fmt.number(n);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = (widget.style ?? const TextStyle()).merge(_tabular);
    final reduce = context.reduceMotion;
    return Semantics(
      label: _text(widget.value),
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) =>
            Text(_text(reduce ? widget.value : _shown(widget.value)), textAlign: widget.textAlign, style: style),
      ),
    );
  }
}

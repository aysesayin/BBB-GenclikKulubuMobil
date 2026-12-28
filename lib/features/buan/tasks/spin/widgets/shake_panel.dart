import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/haptics.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../l10n/l10n.dart';

/// "Salla Kazan": ivmeölçerle sallama algılanınca [onShake]. Sensör yoksa
/// (web, masaüstü) buton her zaman alternatif yoldur.
class ShakePanel extends StatefulWidget {
  const ShakePanel({super.key, required this.onShake, required this.enabled});

  final VoidCallback onShake;
  final bool enabled;

  @override
  State<ShakePanel> createState() => _ShakePanelState();
}

class _ShakePanelState extends State<ShakePanel> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // TODO(varsayım): Eşik 14 m/s², 800 ms içinde 2 tepe — cihaz testinde ayarlanacak.
  static const _threshold = 14.0;
  static const _window = Duration(milliseconds: 800);

  late final AnimationController _wiggle = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  StreamSubscription<UserAccelerometerEvent>? _sub;
  DateTime? _firstPeak;

  /// Sensör yalnız sallama işe yarayacakken dinlenir: çevirme açık ([ShakePanel.enabled]), uygulama ön planda ve
  /// ekran görünür (üstüne sayfa açılınca TickerMode kapanır). sensors_plus arka planda kendiliğinden durmaz; açık
  /// kalan Şans ekranı ivmeölçeri saniyede ~15 kez okumayı sürdürürdü.
  bool _foreground = true;
  bool _visible = true;

  /// Sensör hata verdi (yok / izin yok): yeniden denenmez, buton yolu kalır.
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(ShakePanel old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (foreground == _foreground) return;
    _foreground = foreground;
    _sync();
  }

  void _sync() {
    final want = widget.enabled && _foreground && _visible && !_unavailable;
    if (want && _sub == null) {
      try {
        _sub = userAccelerometerEventStream(
          samplingPeriod: SensorInterval.uiInterval,
        ).listen(_onEvent, onError: (Object _) => _stop(unavailable: true), cancelOnError: true);
      } on Object {
        _stop(unavailable: true);
      }
    } else if (!want) {
      _stop();
    }
  }

  void _stop({bool unavailable = false}) {
    _sub?.cancel();
    _sub = null;
    _firstPeak = null;
    if (unavailable) _unavailable = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.of(context);
    _sync();
    if (context.reduceMotion) {
      _wiggle.stop();
    } else {
      _wiggle.repeat(reverse: true);
    }
  }

  void _onEvent(UserAccelerometerEvent e) {
    if (!widget.enabled) return;
    final g = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (g < _threshold) return;
    final now = DateTime.now();
    final first = _firstPeak;
    if (first == null || now.difference(first) > _window) {
      _firstPeak = now;
      return;
    }
    _firstPeak = null;
    Haptics.medium();
    widget.onShake();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _wiggle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Telefon: ince beyaz kenar, mor degrade ekran, ortada jeton; iki yanda altın hareket izleri.
    final phone = SvgArt(
      '<svg viewBox="0 0 160 200"><defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1">'
      '<stop offset="0" stop-color="${p.buanGradStart.hex}"/><stop offset="1" stop-color="${p.buanGradEnd.hex}"/></linearGradient></defs>'
      '<rect x="44" y="20" width="72" height="150" rx="16" fill="${p.night.hex}" stroke="${p.paper.hex}" stroke-width="3"/>'
      '<rect x="52" y="34" width="56" height="122" rx="9" fill="url(#s)"/>'
      '<rect x="70" y="26" width="20" height="3" rx="1.5" fill="${p.paper.hex}" opacity=".5"/>'
      '<circle cx="80" cy="95" r="17" fill="${p.cta.hex}"/><circle cx="80" cy="95" r="12" fill="none" stroke="${p.paper.hex}" stroke-width="1.5" opacity=".7"/>'
      '<path d="M84 88l-9 7 9 7z" fill="${p.paper.hex}"/>'
      '<path d="M28 62 Q16 95 28 128M14 52 Q-2 95 14 138M132 62 Q144 95 132 128M146 52 Q162 95 146 138" '
      'stroke="${p.cta.hex}" stroke-width="4" fill="none" stroke-linecap="round" opacity=".85"/></svg>',
      width: 160,
      height: 200,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        children: [
          Container(
            width: 250,
            height: 250,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [p.paper.withValues(alpha: .1), p.paper.withValues(alpha: .02)]),
              border: Border.all(color: p.paper.withValues(alpha: .1)),
            ),
            // Sonsuz sallanma kendi katmanında: sayfanın geri kalanı her karede yeniden çizilmez.
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _wiggle,
                child: phone,
                builder: (_, child) => Transform.rotate(angle: (_wiggle.value * 2 - 1) * 8 * math.pi / 180, child: child),
              ),
            ),
          ),
          const SizedBox(height: 26),
          Semantics(
            header: true,
            child: Text(
              l.taskSpinShakeTitle,
              textAlign: TextAlign.center,
              style: AppTypography.display(24, color: p.onNight),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l.taskSpinShakeHint,
            textAlign: TextAlign.center,
            style: AppTypography.body(14, color: p.onNight.withValues(alpha: .75), height: 1.4),
          ),
          const SizedBox(height: 24),
          AppButton(label: l.taskSpinShakeCta, onPressed: widget.enabled ? widget.onShake : null),
        ],
      ),
    );
  }
}

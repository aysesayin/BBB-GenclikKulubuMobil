import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/di/locator.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../l10n/l10n.dart';
import '../app_tour.dart';
import '../tour_target.dart';
import 'tour_overlay.dart';

/// Ana kabuğu sarar; ana sayfa ilk kez göründüğünde tanıtım turunu bir kez başlatır ([AppTour.pending]);
/// Ayarlar'dan istenince yeniden ([AppTour.replay]).
///
/// Tur, ana sayfa önde ve hazır olana kadar bekler (üstte başka sayfa ya da pencere varken başlamaz). Başladığı an
/// "görüldü" yazılır; "Geç", geri tuşu ya da son adım kapatır.
class TourHost extends StatefulWidget {
  const TourHost({super.key, required this.homeActive, required this.child});

  /// Ana sayfa (Keşfet) sekmesi seçili mi.
  final bool homeActive;
  final Widget child;

  @override
  State<TourHost> createState() => _TourHostState();
}

class _TourHostState extends State<TourHost> with WidgetsBindingObserver {
  static const _poll = Duration(milliseconds: 700);

  /// Ana sayfa içeriği (etkinlik kısayolu) bu kadar denemede gelmezse o adım olmadan başlanır.
  static const _feedTries = 4;
  static const _maxTries = 200;

  Timer? _timer;
  int _tries = 0;
  List<TourSpot>? _spots;
  Rect? _lastEvents;
  bool _moving = false;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppTour.replayRequests.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(TourHost old) {
    super.didUpdateWidget(old);
    if (widget.homeActive == old.homeActive) return;
    if (widget.homeActive) {
      _schedule();
    } else if (_spots != null) {
      // Bildirim ya da bağlantı başka sekmeye götürdü: hedefler artık ekranda değil.
      _finish();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AppTour.replayRequests.removeListener(_schedule);
    if (_spots != null) AppTour.active.value = false;
    super.dispose();
  }

  // Ekran döndü ya da boyut değişti: hedeflerin yeri bir sonraki karede yeniden okunur.
  @override
  void didChangeMetrics() {
    if (_spots == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _schedule() {
    _timer?.cancel();
    if (_spots != null || !AppTour.pending) return;
    _tries = 0;
    _timer = Timer.periodic(_poll, (_) => _tryStart());
  }

  bool _onScreen(TourSpot spot) {
    final r = TourTarget.rectOf(spot);
    if (r == null) return false;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    return r.top >= 0 && r.left >= 0 && r.right <= screen.right + .5 && r.bottom <= screen.bottom + .5;
  }

  /// Sekme çubuğunun üstünde, tümüyle görünen öğe (kaydırınca gelen kısayol gösterilmez).
  bool _aboveTabBar(TourSpot spot) {
    final r = TourTarget.rectOf(spot);
    final bar = TourTarget.rectOf(TourSpot.home);
    return r != null && bar != null && _onScreen(spot) && r.bottom <= bar.top;
  }

  bool _visible(TourSpot spot) => spot == TourSpot.events ? _aboveTabBar(spot) : _onScreen(spot);

  void _tryStart() {
    if (!mounted || !AppTour.pending || ++_tries > _maxTries) {
      _timer?.cancel();
      return;
    }
    final front = widget.homeActive && (ModalRoute.of(context)?.isCurrent ?? true);
    if (!front || !_onScreen(TourSpot.home)) return;
    // Ana sayfa yerleşene kadar beklenir: içerik gelirken bloklar yer değiştirir (kısayolun yeri iki yoklamada aynı olmalı).
    final events = TourTarget.rectOf(TourSpot.events);
    final settled = events == _lastEvents;
    _lastEvents = events;
    if (_tries < _feedTries && (events == null || !settled)) return;
    if (!settled) return;
    _timer?.cancel();
    AppTour.markSeen();
    AppTour.active.value = true;
    setState(() {
      _index = 0;
      // Etkinlikler kısayolu çizilmişse adımı kalır: ekranın altındaysa sırası gelince kaydırılır.
      _spots = TourSpot.values.where((s) => s == TourSpot.events ? events != null : _onScreen(s)).toList();
    });
  }

  void _finish() {
    AppTour.active.value = false;
    if (mounted) setState(() => _spots = null);
  }

  /// Sıradaki adıma geçer. Etkinlikler kısayolu ekranın altında kaldıysa önce ana sayfa ona kaydırılır; yine de
  /// görünmeyen öğenin adımı listeden düşer.
  Future<void> _next() async {
    final spots = _spots;
    if (spots == null || _moving) return;
    _moving = true;
    final later = spots.skip(_index + 1).toList();
    while (later.isNotEmpty && !await _reveal(later.first)) {
      later.removeAt(0);
    }
    _moving = false;
    if (!mounted || _spots == null) return;
    if (later.isEmpty) return _finish();
    setState(() {
      _spots = [...spots.take(_index + 1), ...later];
      _index++;
    });
  }

  Future<bool> _reveal(TourSpot spot) async {
    if (_visible(spot)) return true;
    final target = TourTarget.contextOf(spot);
    if (spot != TourSpot.events || target == null) return false;
    await Scrollable.ensureVisible(target, alignment: .35, duration: context.reduceMotion ? Duration.zero : AppDurations.fast);
    // Kaydırmanın yerleşimi bir sonraki karede biter.
    await WidgetsBinding.instance.endOfFrame;
    return mounted && _visible(spot);
  }

  @override
  Widget build(BuildContext context) {
    final spots = _spots;
    final guest = !sl.isRegistered<SessionController>() || sl<SessionController>().isGuest;
    final steps = spots == null ? const <TourStep>[] : AppTour.steps(context.l10n, guest: guest, visible: spots.contains);
    final step = steps.isEmpty ? null : steps[_index.clamp(0, steps.length - 1)];
    final target = step == null ? null : TourTarget.rectOf(step.spot);
    final showing = step != null && target != null;
    return Material(
      type: MaterialType.transparency,
      child: PopScope(
        canPop: !showing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && showing) _finish();
        },
        child: Stack(
          children: [
            widget.child,
            if (showing)
              Positioned.fill(
                child: BlockSemantics(
                  child: TourOverlay(
                    step: step,
                    index: _index.clamp(0, steps.length - 1),
                    count: steps.length,
                    target: target,
                    onNext: _next,
                    onSkip: _finish,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

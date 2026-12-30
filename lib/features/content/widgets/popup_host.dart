import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/di/locator.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/home/app_link.dart';
import '../../../data/repositories/content_repository.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../../tour/app_tour.dart';
import '../optional_content.dart';
import 'popup_views.dart';

/// Panelden yönetilen popup'ı ekranın üstünde gösterir (backend `docs/entegrasyon/mobil-popup.md`): ekran açılınca
/// ve dil değişince `icerik/popuplar?yol=ekran:<screen>` okunur, kitleye ve sıklığa uyan ilk popup tetikleyicisi
/// (hemen / N saniye sonra / ekranın %N'i kaydırılınca) gelince açılır. Uygulamada aynı anda tek popup; ekran
/// görünmüyorsa (başka sekme ya da üstte sayfa/pencere) açılmaz. Ödeme, giriş ve kayıt ekranları sarılmaz.
class PopupHost extends StatefulWidget {
  const PopupHost({super.key, required this.screen, required this.child});

  /// Mobil ekran key'inin adı (`anasayfa`, `buan`).
  final String screen;
  final Widget child;

  @override
  State<PopupHost> createState() => _PopupHostState();
}

class _PopupHostState extends State<PopupHost> with SingleTickerProviderStateMixin {
  /// Uygulama genelinde açık popup var mı (tek popup kuralı).
  static bool _open = false;

  ContentRepository? _repo;
  String? _lang;
  int _seq = 0;
  Timer? _timer;
  SitePopup? _waitingScroll, _card;
  ScrollMetrics? _metrics;
  late final AnimationController _slide;

  // Alt kart açıkken sayfanın görünür alanı kartın üstünde biter: klavyeyle odaklanan öğe kartın altında kalmaz
  // (WCAG 2.4.11). Kartın yüksekliği çizimden sonra ölçülür.
  final _cardKey = GlobalKey();
  double _cardSpace = 0;

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(vsync: this, duration: AppDurations.fast);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = Localizations.localeOf(context).languageCode;
    if (lang == _lang) return;
    _lang = lang;
    _repo ??= optionalContentRepository();
    unawaited(_load());
  }

  @override
  void dispose() {
    _seq++;
    _timer?.cancel();
    _slide.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = _repo;
    if (repo == null) return;
    final seq = ++_seq;
    _timer?.cancel();
    _waitingScroll = null;
    final signedIn = sl.isRegistered<SessionController>() && !sl<SessionController>().isGuest;
    final popup = await repo.popupFor(widget.screen, signedIn: signedIn);
    if (!mounted || seq != _seq || popup == null) return;
    switch (popup.trigger) {
      case PopupTrigger.delay:
        _timer = Timer(Duration(seconds: (popup.triggerValue == 0 ? 1 : popup.triggerValue).clamp(1, 120)), () => _show(popup));
      case PopupTrigger.scroll:
        _waitingScroll = popup;
        // Kaydırılamayan ekranda hemen.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final m = _metrics;
          if (mounted && _waitingScroll == popup && (m == null || m.maxScrollExtent <= 0)) _show(popup);
        });
      case PopupTrigger.immediate:
        WidgetsBinding.instance.addPostFrameCallback((_) => _show(popup));
    }
  }

  bool _onScroll(ScrollNotification n) {
    _track(n.metrics, n.depth);
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    _track(n.metrics, n.depth);
    return false;
  }

  void _track(ScrollMetrics m, int depth) {
    if (depth != 0 || m.axis != Axis.vertical) return;
    _metrics = m;
    final popup = _waitingScroll;
    if (popup == null) return;
    final threshold = (popup.triggerValue == 0 ? 50 : popup.triggerValue).clamp(10, 90);
    final percent = m.maxScrollExtent <= 0 ? 100 : (m.pixels - m.minScrollExtent) / m.maxScrollExtent * 100;
    if (percent >= threshold) _show(popup);
  }

  bool get _visible => mounted && TickerMode.of(context) && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _show(SitePopup popup) async {
    _timer?.cancel();
    _waitingScroll = null;
    final repo = _repo;
    // Tanıtım turu ekrandayken popup açılmaz (tur sayfa değil katman; _visible onu görmez).
    if (repo == null || _open || !_visible || AppTour.active.value) return;
    _open = true;
    unawaited(repo.markPopupShown(popup.id));
    if (popup.format == PopupFormat.bottomCard) {
      setState(() => _card = popup);
      if (context.reduceMotion) {
        _slide.value = 1;
      } else {
        unawaited(_slide.forward(from: 0));
      }
      return;
    }
    final link = await showSitePopupDialog(context, popup);
    _closed(popup, link);
  }

  void _closeCard([AppLink? link]) {
    final popup = _card;
    if (popup == null) return;
    setState(() {
      _card = null;
      _cardSpace = 0;
    });
    _closed(popup, link);
  }

  void _measureCard(double bottom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _card == null) return;
      final box = _cardKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final space = bottom + box.size.height;
      if ((space - _cardSpace).abs() > .5) setState(() => _cardSpace = space);
    });
  }

  void _closed(SitePopup popup, AppLink? link) {
    _open = false;
    unawaited(_repo?.markPopupClosed(popup.id));
    if (link != null && mounted) openLink(context, link);
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom + 8;
    if (card != null) _measureCard(bottom);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetrics,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            Padding(padding: EdgeInsets.only(bottom: card == null ? 0 : _cardSpace), child: widget.child),
            // Alt kart ekranı kilitlemez: içerik kartın üstünde kullanılmaya devam eder.
            if (card != null)
              PositionedDirectional(
                start: 12,
                end: 12,
                bottom: bottom,
                child: SlideTransition(
                  position: _slide.drive(Tween(begin: const Offset(0, 1.2), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))),
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    // Başlıksız kart da adsız kalmaz (site `aria-label`); başlık varsa kendisi okunur.
                    label: card.title == null ? card.imageAlt ?? context.l10n.icrPopupDialogLabel : null,
                    child: Center(
                      child: SitePopupCard(key: _cardKey, popup: card, compact: true, onLink: _closeCard, onClose: _closeCard),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

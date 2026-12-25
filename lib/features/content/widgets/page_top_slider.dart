import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_result.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/page_slider.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../optional_content.dart';
import 'page_slide_card.dart';

/// Ekranın üstünde, panelde o sayfaya atanan slider (site `SayfaUstSlider`; sözleşme `mobil-slider.md`). [path]:
/// `SliderPaths`. Yüklenirken, atama yokken ya da uç düşünce hiçbir şey çizilmez, yer de ayrılmaz ([margin] dahil).
class PageTopSlider extends StatefulWidget {
  const PageTopSlider(this.path, {super.key, this.margin = const EdgeInsets.fromLTRB(20, 12, 20, 0), this.onShown});

  final String path;
  final EdgeInsets margin;

  /// Sonuç belli olunca (ve değişince): slider çiziliyor mu. Ekran kendi vitrinini buna göre gizler.
  final ValueChanged<bool>? onShown;

  /// Canlı kalan sekmeye (BU'AN, Fırsatlar) dönülünce bundan eski slider yeniden sorulur.
  static const maxAge = Duration(minutes: 1);

  @override
  State<PageTopSlider> createState() => _PageTopSliderState();
}

/// Tembel listelerde ekrandan çıkınca atılmaz: geri kaydırınca yeniden yüklenip içerik zıplamasın.
class _PageTopSliderState extends State<PageTopSlider> with AutomaticKeepAliveClientMixin {
  PageSlider? _slider;
  DateTime? _loadedAt;
  String? _language;
  int _request = 0;
  bool _resolved = false;
  bool? _reported;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    final at = _loadedAt;
    final stale = at == null || DateTime.now().difference(at) > PageTopSlider.maxAge;
    if (language != _language || (TickerMode.of(context) && stale)) {
      _language = language;
      unawaited(_load());
    }
  }

  @override
  void didUpdateWidget(PageTopSlider old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path) return;
    _slider = null;
    unawaited(_load());
  }

  Future<void> _load() async {
    final repo = optionalContentRepository();
    if (repo == null) {
      _resolved = true;
      return;
    }
    final request = ++_request;
    _loadedAt = DateTime.now();
    final result = await repo.pageSlider(widget.path);
    if (!mounted || request != _request) return;
    setState(() => _resolved = true);
    switch (result) {
      case Success(:final data):
        setState(() => _slider = data);
      case Failure():
        // Sonraki açılışta yeniden denenir; ekranda duran slider kalır.
        _loadedAt = null;
    }
  }

  void _report(bool shown) {
    if (!_resolved || widget.onShown == null || shown == _reported) return;
    _reported = shown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown?.call(shown);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final slider = _slider;
    if (slider == null) {
      _report(false);
      return const SizedBox.shrink();
    }
    final member = context.select<SessionController?, bool>((s) => s?.isAuthenticated ?? false);
    final access = ChildAccessScope.of(context);
    bool hidden(SlideAction a) => a.link.type != 'web' && isHiddenRoute(routeForLink(a.link), access);
    final slides = [
      for (final s in slider.slides)
        // İlk butonu kapalı bölüme (ör. BU'AN) giden slayt sitedeki gibi hiç gösterilmez.
        if (s.actions.isEmpty || !hidden(s.actions.first))
          (
            slide: s,
            actions: [
              for (final a in slider.campaign ? s.actions.take(1) : s.actions)
                if (!hidden(a) && !(member && a.link.type == 'register')) a,
            ],
          ),
    ];
    _report(slides.isNotEmpty);
    if (slides.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: widget.margin,
      // Slaytlar değişince (yenileme, dil) baştan başlar.
      child: _Carousel(key: ObjectKey(slider), slides: slides, interval: slider.campaign ? null : slider.interval),
    );
  }
}

class _Carousel extends StatefulWidget {
  const _Carousel({super.key, required this.slides, required this.interval});

  final List<({PageSlide slide, List<SlideAction> actions})> slides;

  /// null → kendiliğinden ilerlemez.
  final Duration? interval;

  @override
  State<_Carousel> createState() => _CarouselState();
}

/// Otomatik geçiş "Hareketi azalt"ta, ekran okuyucu açıkken, slaytta odak varken, gizli sekmede ve arka planda durur.
class _CarouselState extends State<_Carousel> {
  Timer? _timer;
  int _index = 0;
  bool _paused = false, _focused = false, _tickerOn = true, _resumed = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        final resumed = s == AppLifecycleState.resumed;
        if (resumed == _resumed) return;
        _resumed = resumed;
        _restart();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerOn = TickerMode.of(context);
    _restart();
  }

  @override
  void didUpdateWidget(_Carousel old) {
    super.didUpdateWidget(old);
    // Giriş/çıkışta süzülen slayt sayısı değişebilir.
    if (_index >= widget.slides.length) _index = 0;
    _restart();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    super.dispose();
  }

  bool get _autoplay =>
      widget.interval != null &&
      widget.slides.length > 1 &&
      !context.reduceMotion &&
      !(MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

  void _restart() {
    _timer?.cancel();
    _timer = null;
    if (!mounted || !_tickerOn || !_resumed || !_autoplay || _paused || _focused) return;
    _timer = Timer.periodic(widget.interval!, (_) => _step(1));
  }

  void _step(int by) {
    final n = widget.slides.length;
    setState(() => _index = (_index + by + n) % n);
  }

  void _goTo(int i) {
    setState(() => _index = i);
    _restart();
  }

  void _onSwipe(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 100) return;
    final ltr = Directionality.of(context) == TextDirection.ltr;
    _step((v < 0) == ltr ? 1 : -1);
    _restart();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final n = widget.slides.length;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l.homeHighlightsSemantics,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (f) {
              _focused = f;
              _restart();
            },
            child: GestureDetector(
              onHorizontalDragEnd: n > 1 ? _onSwipe : null,
              child: PageSlideCard(slides: widget.slides, index: _index),
            ),
          ),
          if (n > 1)
            CarouselDots(
              count: n,
              index: _index,
              onSelect: _goTo,
              paused: _paused,
              onTogglePause: _autoplay
                  ? () {
                      setState(() => _paused = !_paused);
                      _restart();
                    }
                  : null,
            ),
        ],
      ),
    );
  }
}

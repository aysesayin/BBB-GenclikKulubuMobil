import 'package:flutter/material.dart';

import '../theme_strip_controller.dart';
import 'theme_strip_view.dart';

/// Ana sayfada selam başlığının altındaki kutlama şeridi; etkin tema yoksa hiç yer kaplamaz.
///
/// [live] false (iskelet): yalnız çizer. Sayfa içeriğinde true: şerit yokken gelen tema sayfa görünmez olana dek
/// bekletilir ki içerik kişinin elinin altında kaymasın ([ThemeStripController.enter]).
class HomeThemeStrip extends StatefulWidget {
  const HomeThemeStrip({super.key, this.live = true});

  final bool live;

  @override
  State<HomeThemeStrip> createState() => _HomeThemeStripState();
}

class _HomeThemeStripState extends State<HomeThemeStrip> {
  final _controller = optionalThemeStripController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Başka sekme ya da üstteki sayfa: TickerMode kapanır.
    final visible = TickerMode.of(context);
    if (!widget.live) return;
    visible ? _controller?.enter(this) : _leave();
  }

  /// Çizim sürerken bildirim gönderilmesin diye kare bitince.
  void _leave() {
    final controller = _controller;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !TickerMode.of(context)) controller.leave(this);
    });
  }

  @override
  void dispose() {
    if (widget.live) _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => switch (controller.strip) {
        final strip? => Padding(padding: const EdgeInsets.only(top: 12), child: ThemeStripView(strip: strip, controller: controller)),
        null => const SizedBox.shrink(),
      },
    );
  }
}

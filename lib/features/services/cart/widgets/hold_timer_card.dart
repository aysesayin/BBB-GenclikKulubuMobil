import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/cart_view_model.dart';

/// 5 dk rezerv kartı: halka + başlık + mm:ss. Sunucu saatine göre hesaplanmış
/// [CartViewModel.deadline] kullanılır; bitişi ekran düzeyindeki zamanlayıcı da denetler. 5 dk sunucudaki ayırmadır
/// (WCAG 2.2.1 gerçek zamanlı istisna): süre uzatılmaz, "az kaldı" ve "doldu" geçişleri ekranda bir kez duyurulur.
class HoldTimerCard extends StatefulWidget {
  const HoldTimerCard({super.key, required this.vm});

  final CartViewModel vm;

  @override
  State<HoldTimerCard> createState() => _HoldTimerCardState();
}

class _HoldTimerCardState extends State<HoldTimerCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = widget.vm;
    final phase = vm.phase;
    final (bg, fg, title, sub) = switch (phase) {
      HoldPhase.expired => (p.pinkS, p.pinkT, l.svcHoldExpiredTitle, l.svcHoldExpiredSub),
      HoldPhase.low => (p.pinkS, p.pinkT, l.svcHoldLowTitle, l.svcHoldLowSub),
      _ => (p.tealS, p.teal, l.svcHoldActiveTitle, l.svcHoldActiveSub),
    };
    final deadline = vm.deadline ?? vm.now();
    final timeStyle = AppTypography.display(28, color: fg).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final countdown = CountdownText(
      key: ValueKey(deadline),
      deadline: deadline,
      now: vm.now,
      style: timeStyle,
      onFinished: vm.checkExpiry,
    );
    // Büyük yazıda sayaç metnin altına iner: başlık dar sütunda sözcük ortasından bölünmez (WCAG 1.4.4).
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    // Durum (az kaldı / doldu) ve açıklaması etikette; geçişler ekran düzeyinde bir kez duyurulur (WCAG 4.1.3).
    final label = phase == HoldPhase.expired ? '$title. $sub' : '${l.svcHoldTimerSemantics(title, Fmt.mmss(vm.remaining))}. $sub';
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.tile)),
        child: Row(
          children: [
            ProgressRing(value: vm.holdProgress, color: fg, track: fg.withValues(alpha: .2), size: 40, stroke: 5),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UnbrokenText(title, style: AppTypography.body(15, weight: FontWeight.w900, color: fg)),
                  UnbrokenText(sub, style: AppTypography.body(12, color: fg)),
                  if (stacked) countdown,
                ],
              ),
            ),
            if (!stacked) ...[const SizedBox(width: 8), countdown],
          ],
        ),
      ),
    );
  }
}

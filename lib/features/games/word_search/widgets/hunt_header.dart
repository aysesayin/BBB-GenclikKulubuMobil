import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/word_search_view_model.dart';
import 'hunt_style.dart';

/// Oyunun üstü: "GÜNÜN TEMASI", tema adı, bulunan x/7 ve süre çipleri, İpucu düğmesi. Büyük yazıda çipler ve düğme
/// alt satıra iner. Oyun bugünün turundaysa ([inTour]) altında tur şartı satırı ([GameRuleHint]): "2 ipucu tur için
/// güvenli", hak bitince "İpucu alırsan tur için doğru sayılmaz", aşılınca sınırın geçildiği.
class HuntHeader extends StatelessWidget {
  const HuntHeader({super.key, required this.vm, required this.onHint, this.onTick, this.inTour = false});

  final WordSearchViewModel vm;
  final VoidCallback? onHint;

  /// Oyun bugünün Günün Turu'nda: şart satırı yalnız o zaman.
  final bool inTour;

  /// Sayaç her saniye çağırır (gece yarısı yeni güne geçmek için `checkDay`).
  final VoidCallback? onTick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final found = l.gameHuntFoundChip(vm.foundCount, vm.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.upper(l.gameHuntThemeOfDay),
          style: AppTypography.body(12, weight: FontWeight.w900, color: p.teal).copyWith(letterSpacing: 1.2),
        ),
        const SizedBox(height: 2),
        Semantics(
          header: true,
          child: Text(huntThemeName(l, vm.theme), style: AppTypography.display(30, color: p.ink)),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                HuntPill(icon: AppIcons.search, text: found, semanticLabel: found),
                _Clock(vm: vm, onTick: onTick),
              ],
            ),
            AppButton.outline(
              label: l.gameHuntHint,
              icon: AppIcons.sparkle,
              expand: false,
              semanticLabel: '${l.gameHuntHint}. ${l.gameHuntHintHelp}',
              onPressed: onHint,
            ),
          ],
        ),
        if (inTour) ...[
          const SizedBox(height: 10),
          GameRuleHint(
            text: vm.hints > vm.threshold ? l.gameHuntRuleExceeded : l.gameHuntRuleSafe(vm.safeHintsLeft),
            exceeded: vm.hints > vm.threshold,
          ),
        ],
      ],
    );
  }
}

/// Küçük bilgi çipi: ikon + metin (rakamlar eş genişlikte).
class HuntPill extends StatelessWidget {
  const HuntPill({super.key, required this.icon, required this.text, required this.semanticLabel});

  final String icon;
  final String text;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.sf,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: p.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: 16, color: p.teal),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  style: AppTypography.body(
                    15,
                    weight: FontWeight.w900,
                    color: p.ink,
                  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Süre çipi: oyun sürerken her saniye yenilenir.
class _Clock extends StatefulWidget {
  const _Clock({required this.vm, this.onTick});

  final WordSearchViewModel vm;
  final VoidCallback? onTick;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      widget.onTick?.call();
      if (widget.vm.running) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = GameStat.formatSeconds(widget.vm.elapsed.inSeconds);
    return HuntPill(icon: AppIcons.clock, text: time, semanticLabel: context.l10n.gameHuntTimeLabel(time));
  }
}

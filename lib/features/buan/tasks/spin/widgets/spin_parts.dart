import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/utils/haptics.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../l10n/l10n.dart';

/// Koyu zemin üzerinde iki seçenekli sekme (Çark / Salla Kazan): cam zemin, seçili sekme beyaz hap.
class SpinModeTabs extends StatelessWidget {
  const SpinModeTabs({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.paper.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.paper.withValues(alpha: .1)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Pressable(
                onTap: () => onChanged(i),
                haptic: PressHaptic.selection,
                selected: i == index,
                borderRadius: BorderRadius.circular(20),
                // Seçili olmayan sekme koyu zeminde: örtü açık renkte ki basış görünsün.
                overlayColor: i == index ? null : p.paper,
                child: AnimatedContainer(
                  duration: AppDurations.fast,
                  // Büyük yazıda sekme içeriğe göre uzar (WCAG 1.4.4).
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    // Saydam beyaz: geçişte gri ara ton görünmesin.
                    color: i == index ? p.paper : p.paper.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: i == index
                        ? [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 10, offset: const Offset(0, 3))]
                        : null,
                  ),
                  child: Text(
                    labels[i],
                    style: AppTypography.body(14, weight: FontWeight.w800, color: i == index ? p.onTile : p.onNight.withValues(alpha: .75)),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Bugün 1 hakkın var" cam çip; [active] → yeşil nokta, değilse soluk.
class SpinChanceChip extends StatelessWidget {
  const SpinChanceChip({super.key, required this.label, this.active = true});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      // Büyük yazıda içeriğe göre uzar (WCAG 1.4.4).
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: p.paper.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.paper.withValues(alpha: .12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? p.glow : p.onNight.withValues(alpha: .35),
              boxShadow: active ? [BoxShadow(color: p.glow.withValues(alpha: .6), blurRadius: 6)] : null,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: AppTypography.body(12, weight: FontWeight.w800, color: p.onNight),
          ),
        ],
      ),
    );
  }
}

/// Çarkın altındaki cam bilgi kutusu.
class SpinInfoPanel extends StatelessWidget {
  const SpinInfoPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: p.paper.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.paper.withValues(alpha: .1)),
      ),
      child: child,
    );
  }
}

/// Kazanç penceresi: scrim + pop kartı (450 ms easeOutBack). Üstte mor degrade alanda maskot ve tutar,
/// altta beyaz alanda not ve buton.
class SpinWinDialog extends StatelessWidget {
  const SpinWinDialog({super.key, required this.amount, required this.onClose});

  final int amount;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.buanGradStart, p.buanGradEnd]),
            ),
            child: Column(
              children: [
                const Mascot(mood: MascotMood.celebrate, size: 84),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text(
                    l.taskSpinWinTitle,
                    textAlign: TextAlign.center,
                    style: AppTypography.display(22, color: p.paper),
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l.buanAmount(Fmt.signed(amount)), style: AppTypography.number(42, color: p.cta)),
                  ),
                ),
              ],
            ),
          ),
          ColoredBox(
            color: p.paper,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
              child: Column(
                children: [
                  Text(
                    l.taskSpinWinNote,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(14, color: p.onTile.withValues(alpha: .7), height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  AppButton(label: l.taskSpinWinCta, onPressed: onClose),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Positioned.fill(
      child: ColoredBox(
        color: p.scrim,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              // Sayfa içinde çizilen pencere: ekran okuyucuda ayrı bölüm, adıyla okunur (WCAG 4.1.2).
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: l.taskSpinWinTitle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: context.reduceMotion ? 1 : .6, end: 1),
                    duration: const Duration(milliseconds: 450),
                    curve: const Cubic(.34, 1.56, .64, 1),
                    builder: (_, v, child) => Opacity(
                      opacity: ((v - .6) / .4).clamp(0, 1),
                      child: Transform.scale(scale: v, child: child),
                    ),
                    child: card,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

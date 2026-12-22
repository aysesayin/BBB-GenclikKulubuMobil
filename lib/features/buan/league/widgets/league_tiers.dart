import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';

/// Lig merdiveni (sitedeki gibi): bütün kademeler alttan üste, aralarında ok; kişinin kademesinde "Senin ligin" rozeti.
/// Şerit yatay kayar, seçili kademe görünür alana gelir.
class LeagueTierPicker extends StatefulWidget {
  const LeagueTierPicker({super.key, required this.tiers, required this.selected, required this.onSelected});

  final List<BuanLeagueTier> tiers;

  /// [BuanLeagueTier.order].
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  State<LeagueTierPicker> createState() => _LeagueTierPickerState();
}

class _LeagueTierPickerState extends State<LeagueTierPicker> {
  final _keys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(LeagueTierPicker old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = _keys[widget.selected]?.currentContext;
    if (mounted && target != null && target.mounted) {
      unawaited(Scrollable.ensureVisible(target, alignment: .5, duration: AppDurations.fast));
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l.ligTiersLabel,
      child: PillRow(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        gap: 6,
        children: [
          for (final (i, t) in widget.tiers.indexed) ...[
            if (i > 0) AppIcon(AppIcons.chevronRight, size: 16, color: context.palette.mut, strokeWidth: 2.4),
            _TierStep(
              key: _keys.putIfAbsent(t.order, GlobalKey.new),
              tier: t,
              selected: t.order == widget.selected,
              onTap: () => widget.onSelected(t.order),
            ),
          ],
        ],
      ),
    );
  }
}

/// Merdivenin basamağı: seçili basamak mor çerçeveli, kişinin ligi rozetli.
class _TierStep extends StatelessWidget {
  const _TierStep({super.key, required this.tier, required this.selected, required this.onTap});

  final BuanLeagueTier tier;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final radius = BorderRadius.circular(22);
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      scale: PressScale.small,
      selected: selected,
      borderRadius: radius,
      semanticLabel: tier.mine ? l.ligTierMine(tier.name) : tier.name,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: AppDurations.chip,
          // Büyük yazıda (WCAG 1.4.4) basamak içeriğe göre uzar.
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? p.purS : p.sf,
            borderRadius: radius,
            border: Border.all(color: selected ? p.purT : p.line, width: 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tier.name,
                style: AppTypography.body(14, weight: FontWeight.w900, color: selected ? p.purT : p.ink),
              ),
              if (tier.mine) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: selected ? p.sf : p.purS, borderRadius: BorderRadius.circular(12)),
                  child: Text(l.ligYours, style: AppTypography.body(11, weight: FontWeight.w800, color: p.purT)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Başka ligin sıralaması açıkken: salt okunur olduğunu söyler, kendi ligine döndürür.
class LeagueWatchingCard extends StatelessWidget {
  const LeagueWatchingCard({super.key, required this.joined, required this.onBack});

  final bool joined;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.ligWatching, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink)),
          AppButton.text(label: joined ? l.ligBackToMine : l.ligBackToStart, icon: AppIcons.back, expand: false, onPressed: onBack),
        ],
      ),
    );
  }
}

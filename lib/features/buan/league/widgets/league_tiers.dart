import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';

/// Lig seçici (sitedeki merdiven): bütün kademeler alttan üste, kişinin kademesi "Senin ligin" yazar. Şerit yatay kayar,
/// seçili kademe görünür alana gelir.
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
        children: [
          for (final t in widget.tiers)
            FilterPill(
              key: _keys.putIfAbsent(t.order, GlobalKey.new),
              label: t.mine ? l.ligTierMine(t.name) : t.name,
              selected: t.order == widget.selected,
              onTap: () => widget.onSelected(t.order),
            ),
        ],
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

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/group_format.dart';
import '../../widgets/svc_navigation.dart';
import '../view_model/sports_school_view_model.dart';
import 'branch_card.dart';

/// Branş kartına dokununca: tek program → doğrudan açılır; birden çok (farklı tesis / saat) → önce seçim listesi.
/// [subtitle] listede branş adının altında (ör. seçili dönem).
Future<void> openBranch(BuildContext context, BranchTile tile, {String? subtitle}) async {
  final choices = tile.choices;
  if (choices.isEmpty) return;
  final o = choices.length == 1 ? choices.single : await _pickProgram(context, tile, choices, subtitle);
  if (o == null || !context.mounted) return;
  openBranchOffer(context, o);
}

/// Seansla satılan program (kort kiralama) takvim ekranında; dönemlik program (spor okulu: takvimde seans yok, grup
/// başvuruda seçilir) program sayfasında açılır.
void openBranchOffer(BuildContext context, BranchOffer o) {
  if (o.sessionSale) return openSessions(context, o.itemId);
  Haptics.selection();
  context.push(Routes.event(o.itemId));
}

Future<BranchOffer?> _pickProgram(BuildContext context, BranchTile tile, List<BranchOffer> choices, String? subtitle) =>
    AppSheet.show<BranchOffer>(
      context,
      builder: (ctx) {
        final p = ctx.palette;
        final l = ctx.l10n;
        final sub = [?subtitle, l.svcSportsProgramCount('${choices.length}')].where((s) => s.isNotEmpty).join(' · ');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(tile.branch.name, style: AppTypography.display(24, color: p.ink))),
            const SizedBox(height: 4),
            Text(sub, style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut)),
            const SizedBox(height: 16),
            for (final o in choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ProgramRow(tile: tile, offer: o, onTap: () => Navigator.of(ctx).pop(o)),
              ),
          ],
        );
      },
    );

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({required this.tile, required this.offer, required this.onTap});

  final BranchTile tile;
  final BranchOffer offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(AppRadii.md);
    final (quota, color) = BranchCard.quotaOf(context, BranchTile(tile.branch, offer));
    final title = offer.facility.isEmpty ? tile.branch.name : offer.facility;
    final sub = [
      GroupFormat.ages(l, offer.minAge, offer.maxAge),
      GroupFormat.schedule(context, offer.days, offer.start, offer.end),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      borderRadius: br,
      semanticLabel: [title, sub, quota].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          decoration: BoxDecoration(color: p.bg, borderRadius: br, border: Border.all(color: p.line, width: 1.5)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(sub, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(quota, style: AppTypography.body(13, weight: FontWeight.w900, color: color)),
              const SizedBox(width: 4),
              AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.6),
            ],
          ),
        ),
      ),
    );
  }
}

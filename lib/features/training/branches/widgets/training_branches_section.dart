import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../../services/widgets/service_row_card.dart';
import '../../../services/widgets/services_icons.dart';
import '../../../services/widgets/svc_format.dart';
import '../view_model/training_branches_view_model.dart';

/// Spor Okulları'nda branş kartlarının altındaki "Antrenman branşları": satır branş sayfasını açar.
class TrainingBranchesSection extends StatelessWidget {
  const TrainingBranchesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final branches = context.watch<TrainingBranchesViewModel>().branches;
    if (branches.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.trnBranchesTitle, padding: EdgeInsets.zero),
          const SizedBox(height: 2),
          Text(l.trnBranchesNote, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.35)),
          const SizedBox(height: 12),
          for (var i = 0; i < branches.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Builder(builder: (context) {
              final b = branches[i];
              final sub = [
                l.trnGroupCount(b.groupCount),
                if (b.monthlyFee > 0) l.trnMonthly(SvcFmt.price(context, b.monthlyFee)),
              ].join(' · ');
              return ServiceRowCard(
                icon: SvcIcons.of(b.icon),
                tileColor: SvcFmt.tile(p, i % 6 + 1),
                title: b.name,
                subtitle: sub,
                semanticLabel: '${b.name}, $sub',
                trailing: AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.6),
                onTap: () => context.push(Routes.trainingBranch(b.slug)),
              );
            }),
          ],
        ],
      ),
    );
  }
}

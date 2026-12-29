import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/exam_result.dart';
import '../../../../data/repositories/exam_result_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_icons.dart';
import '../../widgets/profile_ui.dart';
import '../exam_result_format.dart';
import '../view_model/exam_results_view_model.dart';

/// Profil › Sınav Sonuçlarım (`/profil/sinav-sonuclarim`, yalnız canlı; web `hesabim/sinav-sonuclari`).
/// "Sonucunuz açıklandı" bildirimi (`SINAV_SONUCU_ACIKLANDI`) bu ekrana açılır.
class ExamResultsView extends StatelessWidget {
  const ExamResultsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => ExamResultsViewModel(sl<ExamResultRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ExamResultsViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.exrTitle),
          Expanded(
            child: ViewStateBuilder<List<ExamResult>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [84, 84, 84]),
              empty: (_) => EmptyState(
                title: l.exrEmptyTitle,
                message: l.exrEmptyBody,
                ctaLabel: l.exrEmptyCta,
                onCta: () => context.push(Routes.applications),
              ),
              builder: (context, results, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(),
                    Text(l.exrIntro, style: AppTypography.body(13, color: context.palette.mut, height: 1.4)),
                    const SizedBox(height: 14),
                    for (final r in results)
                      Padding(padding: const EdgeInsets.only(bottom: 10), child: _ResultCard(result: r)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final ExamResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final subtitle = ExamResultFormat.subtitle(result, Localizations.localeOf(context).languageCode);
    final owner = result.childName == null ? l.exrOwn : l.exrChild(result.childName!);
    return AppCard(
      onTap: () => context.push(Routes.examResult(result.id)),
      semanticLabel: [result.examName, subtitle, owner].where((s) => s.isNotEmpty).join(', '),
      child: Row(
        children: [
          IconTile(icon: ProfileIcons.document, color: p.tile5),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TitleSubtitle(title: result.examName, subtitle: subtitle),
                const SizedBox(height: 4),
                Text(owner, style: AppTypography.body(12, weight: FontWeight.w900, color: p.ink)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppIcon(AppIcons.chevronRight, size: 18, color: p.mut),
        ],
      ),
    );
  }
}

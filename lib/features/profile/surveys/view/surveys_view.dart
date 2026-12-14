import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/survey.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../data/repositories/survey_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/list_skeleton.dart';
import '../view_model/surveys_view_model.dart';
import '../widgets/survey_widgets.dart';

/// I · Anketler (tam ekran): katıldığın programlar için gönderilen memnuniyet anketleri ve genel anketler. BU'AN
/// görevine bağlı genel ankette "+N BUAN" rozeti (bkz. [SurveysViewModel.rewardOf]); oy yüzdeleri canlıda yok.
class SurveysView extends StatelessWidget {
  const SurveysView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => SurveysViewModel(
      sl<SurveyRepository>(),
      buan: sl.isRegistered<BuanRepository>() ? sl<BuanRepository>() : null,
    )..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SurveysViewModel>();
    final l = context.l10n;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.profileMenuSurveys),
          Expanded(
            child: ViewStateBuilder<List<SurveySummary>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [76, 92, 92]),
              // Başvurularım Profil sekmesinin içinde: bu tam ekran sayfadan `push` kök yığına sekme kabuğunu ikinci
              // kez (aynı sayfa anahtarıyla) koyar, Navigator assert'e düşer. `go` sekmeye geçer.
              empty: (context) => EmptyState(
                title: l.surveysEmptyTitle,
                message: l.surveysEmptyMessage,
                ctaLabel: l.profileMenuApplications,
                onCta: () => context.go(Routes.applications),
              ),
              builder: (context, data, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.paddingOf(context).bottom + 32),
                  children: [
                    if (offline) const Padding(padding: EdgeInsets.only(bottom: 12), child: OfflineBanner(margin: EdgeInsets.zero)),
                    Text(l.surveysIntro, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: context.palette.mut)),
                    const SizedBox(height: 14),
                    for (var i = 0; i < data.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      SurveyTile(
                        survey: data[i],
                        answered: data[i].answered || vm.isAnswered(data[i].id),
                        reward: vm.rewardOf(data[i]),
                        onOpen: () => _open(context, data[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Form `true` ile kapanırsa anket "Yanıtlandı" olur (teşekkür / BU'AN notunu form gösterir).
  Future<void> _open(BuildContext context, SurveySummary s) async {
    final vm = context.read<SurveysViewModel>();
    final sent = await context.push<bool>(Routes.survey(s.id));
    if (sent != true || !context.mounted) return;
    vm.markAnswered(s.id);
  }
}

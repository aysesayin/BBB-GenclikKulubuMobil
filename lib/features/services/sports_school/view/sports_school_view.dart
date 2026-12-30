import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/content/slider_paths.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/content/site_content.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../data/repositories/training_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/page_top_slider.dart';
import '../../../faq/widgets/faq_section.dart';
import '../../../training/branches/view_model/training_branches_view_model.dart';
import '../../../training/branches/widgets/training_branches_section.dart';
import '../../widgets/service_row_card.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../view_model/sports_school_view_model.dart';
import '../widgets/branch_card.dart';
import '../widgets/branch_programs.dart';
import '../widgets/sports_filter.dart';

/// H4 · Spor Okulları (Keşfet sekmesi içinde). Havuz akışıyla aynı: branş → dönem → grup/seans → satın al.
/// Sekme yok: Tenis kendi sayfasında (`TennisView`, ana sayfadaki Tenis kısayolu, `Routes.tennis`).
class SportsSchoolView extends StatelessWidget {
  const SportsSchoolView({super.key});

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SportsSchoolViewModel(sl<FacilityRepository>())..load()),
          ChangeNotifierProvider(create: (_) => TrainingBranchesViewModel(sl<TrainingRepository>())..load()),
        ],
        child: Scaffold(
          backgroundColor: context.palette.bg,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(title: context.l10n.svcSportsTitle),
              const Expanded(child: _SchoolsTab()),
            ],
          ),
        ),
      );
}

/// Branşın programı program sayfasında (kort kiralamada da; saat orada Başvur'la seçilir); birden çok tesis / saat varsa
/// önce seçim listesi (altında seçili dönem).
void _open(BuildContext context, BranchTile t) {
  final term = context.read<SportsSchoolViewModel>().term;
  openBranch(context, t, subtitle: term == null ? null : sportTermLabel(context.l10n, term));
}

/// Alt boşluk: alt navigasyonun altında kalmasın.
EdgeInsets _listPadding(BuildContext context) =>
    EdgeInsets.only(bottom: AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom);

/// Spor Okulları: üstte sabit dönem + yaş seçicisi (liste kaydırılınca da yerinde), altında branş ızgarası ve SSS.
class _SchoolsTab extends StatelessWidget {
  const _SchoolsTab();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SportsSchoolViewModel>();
    final easy = context.easyMode;
    return ViewStateBuilder<SportsCatalog>(
      state: vm.state,
      onRetry: vm.load,
      skeleton: (_) => const _Skeleton(),
      builder: (context, _, {required offline}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SportsFilterBar(vm: vm, ages: vm.termAgeGroups.isEmpty ? null : vm.termAgeGroups),
          Expanded(
            child: ListView(
              padding: _listPadding(context),
              children: [
                const PageTopSlider(SliderPaths.sportsSchools),
                if (offline) const OfflineBanner(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: easy ? _BranchRows(tiles: vm.branches) : _BranchGrid(tiles: vm.branches),
                ),
                const TrainingBranchesSection(),
                // Sayfanın konusuna ait SSS (boşsa çizilmez).
                const FaqSection(category: FaqCategory.sportsSchool, padding: EdgeInsets.symmetric(horizontal: 20)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BranchGrid extends StatelessWidget {
  const _BranchGrid({required this.tiles});

  final List<BranchTile> tiles;

  @override
  Widget build(BuildContext context) {
    if (tiles.isEmpty) {
      return SizedBox(height: 360, child: EmptyState(title: context.l10n.svcSportsEmptyTitle, message: context.l10n.svcSportsEmptyMessage));
    }
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 12.0;
        final w = (c.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in tiles)
              SizedBox(
                width: w,
                child: BranchCard(tile: t, onTap: t.offer == null ? null : () => _open(context, t)),
              ),
          ],
        );
      },
    );
  }
}

/// Kolay Mod: 3 sütunlu ızgara yerine 64 px karolu dikey satırlar.
class _BranchRows extends StatelessWidget {
  const _BranchRows({required this.tiles});

  final List<BranchTile> tiles;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (tiles.isEmpty) {
      return SizedBox(height: 360, child: EmptyState(title: context.l10n.svcSportsEmptyTitle, message: context.l10n.svcSportsEmptyMessage));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in tiles) ...[
          Builder(builder: (context) {
            final (quota, color) = BranchCard.quotaOf(context, t);
            // Teklifsiz branş pasif (boş dokunma yok, ekran okuyucuda "devre dışı"); soluk katman yerine gri kart.
            return ServiceRowCard(
              icon: SvcIcons.of(t.branch.icon),
              tileColor: SvcFmt.tile(p, t.branch.tile),
              title: t.branch.name,
              subtitle: quota,
              semanticLabel: context.l10n.svcBranchSemantics(t.branch.name, quota),
              onTap: t.offer == null ? null : () => _open(context, t),
              trailing: Text(quota, style: AppTypography.body(13, weight: FontWeight.w900, color: color)),
            );
          }),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  // Dar / kısa ekranda iskelet taşmaz: seçici kutuları daralır, alttan kırpılır (kaydırılmaz).
  @override
  Widget build(BuildContext context) => Shimmer(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            children: [
              const Row(
                children: [
                  Expanded(flex: 3, child: SkeletonBox(height: 56, radius: AppRadii.md)),
                  SizedBox(width: 8),
                  Expanded(flex: 2, child: SkeletonBox(height: 56, radius: AppRadii.md)),
                ],
              ),
              const SizedBox(height: 16),
              for (var r = 0; r < 3; r++) ...[
                const Row(children: [
                  Expanded(child: SkeletonBox(height: 120, radius: 22)),
                  SizedBox(width: 12),
                  Expanded(child: SkeletonBox(height: 120, radius: 22)),
                  SizedBox(width: 12),
                  Expanded(child: SkeletonBox(height: 120, radius: 22)),
                ]),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      );
}

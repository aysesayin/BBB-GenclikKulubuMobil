import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/content/site_content.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../faq/widgets/faq_section.dart';
import '../../tennis/view_model/tennis_view_model.dart';
import '../../tennis/widgets/tennis_list.dart';
import '../../widgets/service_row_card.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../view_model/sports_school_view_model.dart';
import '../widgets/branch_card.dart';
import '../widgets/branch_programs.dart';
import '../widgets/sports_filter.dart';

/// H4 · Spor Okulları ve Tenis (Keşfet sekmesi içinde). Havuz akışıyla aynı:
/// branş → dönem → grup/seans → satın al.
class SportsSchoolView extends StatelessWidget {
  const SportsSchoolView({super.key, this.initialTab = 0});

  /// 0 → Spor Okulları, 1 → Tenis (ana sayfadaki Tenis kısayolu, `Routes.tennis`).
  final int initialTab;

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SportsSchoolViewModel(sl<FacilityRepository>(), initialTab: initialTab)..load()),
          ChangeNotifierProvider(lazy: false, create: (_) => TennisViewModel(sl<FacilityRepository>())..load()),
        ],
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SportsSchoolViewModel>();
    final p = context.palette;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.svcSportsTitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: SegmentedTabs(labels: [l.svcSportsTabSchools, l.svcSportsTabTennis], index: vm.tab, onChanged: vm.setTab),
          ),
          // Tenis kendi listesini kendisi yükler: Spor Okulları kataloğunu (5 istek) beklemez.
          Expanded(child: vm.tab == 1 ? const _TennisTab() : const _SchoolsTab()),
        ],
      ),
    );
  }
}

/// Branşın programı: spor okulu (dönemlik) program sayfasında, kort kiralama takvimde; birden çok tesis / saat varsa
/// önce seçim listesi (altında seçili dönem).
void _open(BuildContext context, BranchTile t) =>
    openBranch(context, t, subtitle: context.read<SportsSchoolViewModel>().term?.label);

/// Alt boşluk: alt navigasyonun altında kalmasın.
EdgeInsets _listPadding(BuildContext context) =>
    EdgeInsets.only(bottom: AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom);

/// Spor Okulları sekmesi: üstte sabit dönem + yaş seçicisi (liste kaydırılınca da yerinde), altında branş ızgarası ve SSS.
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
                if (offline) const OfflineBanner(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: easy ? _BranchRows(tiles: vm.branches) : _BranchGrid(tiles: vm.branches),
                ),
                // Sekmenin konusuna ait SSS (boşsa çizilmez).
                const FaqSection(category: FaqCategory.sportsSchool, padding: EdgeInsets.symmetric(horizontal: 20)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tenis sekmesi: ürün listesi ve SSS. Dönem süzgeci tenis ürünlerini süzmez, çizilmez; yaş seçicisi yalnız yaşa bağlı
/// ürün varsa ve katalog geldiyse.
class _TennisTab extends StatelessWidget {
  const _TennisTab();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SportsSchoolViewModel>();
    final byAge = context.select<TennisViewModel, bool>((t) => t.hasAgeGroups) && vm.ageGroups.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (byAge) SportsFilterBar(vm: vm, showTerm: false, ages: vm.ageGroups),
        Expanded(
          child: ListView(
            padding: _listPadding(context),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, byAge ? 12 : 16, 20, 24),
                child: TennisList(ageGroupId: byAge ? vm.ageGroupId : null),
              ),
              const FaqSection(category: FaqCategory.tennis, padding: EdgeInsets.symmetric(horizontal: 20)),
            ],
          ),
        ),
      ],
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

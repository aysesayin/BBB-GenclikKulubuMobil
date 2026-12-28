import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/child_league_view_model.dart';
import '../view_model/league_view_model.dart';
import '../widgets/child_league_section.dart';
import '../widgets/league_join.dart';
import '../widgets/league_status_card.dart';
import '../widgets/league_widgets.dart';

/// E4 · Haftalık Lig (A tasarımı "Önce sen", 21 Ara 2026): üstte tek durum kartı ([LeagueStatusCard]), altında sade
/// sıralama. Podyum, kural kutusu, lig şeridi ve yapışkan "Sen" satırı bilerek yok. Canlıda katılım açık rızayla:
/// katılmayan karttan katılır ve başlangıç kademesinin önizlemesini görür; katılanın ayarı (ilçe, ayrıl) listenin
/// altında.
class LeagueView extends StatelessWidget {
  const LeagueView({super.key});

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => LeagueViewModel(sl<BuanRepository>())..load()),
      // Veli bölümü: çocukların lig katılımı (çocuk yoksa ya da misafirse görünmez).
      ChangeNotifierProvider(create: (_) => ChildLeagueViewModel(sl<BuanRepository>())..load()),
    ],
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LeagueViewModel>();
    final l = context.l10n;
    final tabBar = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    final failed = switch (vm.state) {
      ViewError(cached: null) => true,
      _ => false,
    };
    // Lig ucu okunamazsa sayfa açık durmaz ("Yakında" yok).
    return LeaveWhenUnavailable(
      unavailable: vm.soon,
      fallback: Routes.buan,
      child: Scaffold(
        backgroundColor: context.palette.bg,
        body: Column(
          children: [
            AppBackHeader(title: l.buanLeagueTitle),
            // Başka lig açılamadıysa kart yerinde kalır: kendi ligine buradan dönülür.
            if (failed && vm.tiers.isNotEmpty) LeagueStatusCard(vm: vm),
            Expanded(
              child: ViewStateBuilder<BuanLeague>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => MediaQuery.removePadding(context: context, removeTop: true, child: const _Skeleton()),
                builder: (context, league, {required offline}) => _Content(vm: vm, league: league, offline: offline, bottom: tabBar + 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Durum kartı, başlık ve satırların yeri.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      children: const [
        SkeletonBox(height: 190, radius: AppRadii.card),
        SizedBox(height: 26),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SkeletonBox(width: 120, height: 24),
        ),
        SizedBox(height: 16),
        SkeletonBox(height: 400, radius: AppRadii.tile),
      ],
    ),
  );
}

class _DistrictButton extends StatelessWidget {
  const _DistrictButton({required this.vm, required this.districts});

  final LeagueViewModel vm;
  final List<BuanDistrict> districts;

  Future<void> _pick(BuildContext context) async {
    final id = await pickLeagueDistrict(context, districts, vm.districtId);
    if (id != null) await vm.setDistrict(id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final count = l.buanLeagueDistrictCount(districts.length).replaceFirst('·', '').trim();
    return Pressable(
      onTap: () => _pick(context),
      scale: PressScale.small,
      borderRadius: BorderRadius.circular(22),
      // Ad, görünen metni aynı sırayla içerir ("Nilüfer, 12 ilçe"); ne yaptığı ipucunda (WCAG 2.5.3).
      semanticLabel: '${vm.districtName ?? l.buanLeagueDistrictPick}, $count',
      semanticHint: vm.districtName == null ? null : l.buanLeagueDistrictPick,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: ShapeDecoration(color: p.sf, shape: StadiumBorder(side: BorderSide(color: p.line, width: 1.5))),
          child: Container(
            height: AppSpacing.minTouch,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  vm.districtName ?? l.buanLeagueDistrictPick,
                  style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
                ),
                const SizedBox(width: 6),
                Text(l.buanLeagueDistrictCount(districts.length), style: AppTypography.body(14, color: p.mut)),
                const SizedBox(width: 8),
                AppIcon(AppIcons.chevronDown, size: 16, color: p.ink, strokeWidth: 2.6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.vm, required this.league, required this.offline, required this.bottom});

  final LeagueViewModel vm;
  final BuanLeague league;
  final bool offline;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (!league.enabled) {
      return EmptyState(title: l.buanLeagueOffTitle, message: l.buanLeagueOffMessage);
    }
    final watching = league.watching;
    final district = league.scope == BuanLeagueScope.district;
    final place = league.districts.where((d) => d.id == vm.districtId).firstOrNull;
    return RefreshIndicator(
      onRefresh: () => Future.wait([vm.refresh(), context.read<ChildLeagueViewModel>().load()]),
      child: ListView(
        padding: EdgeInsets.only(bottom: bottom),
        children: [
          if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
          LeagueStatusCard(vm: vm, league: league),
          if (!watching && (league.join == BuanLeagueJoin.parentRequired || league.join == BuanLeagueJoin.ineligible))
            LeagueNoticeCard(join: league.join),
          LeagueListHeader(
            // İlçe seçilebiliyorsa adı alttaki düğmede yazar.
            title: district && place != null && !league.districtBrowsable ? leagueDistrictName(l, place) : l.ligRanking,
            scope: vm.showScopes ? vm.scope : null,
            onScope: vm.setScope,
          ),
          if (district && league.districtBrowsable && league.districts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _DistrictButton(vm: vm, districts: league.districts),
              ),
            ),
          // Başka kapsam ya da lig yüklenirken önceki sıralama soluk durur.
          AnimatedOpacity(
            opacity: vm.switching ? .4 : 1,
            duration: AppDurations.fast,
            child: league.entries.isEmpty
                ? _EmptyRanking(watching: watching)
                : LeagueRanking(vm: vm, league: league),
          ),
          if (league.join == BuanLeagueJoin.joined && !league.districtBrowsable && !watching) LeagueMembershipCard(league: league),
          if (!watching) ChildLeagueSection(league: league),
        ],
      ),
    );
  }
}

class _EmptyRanking extends StatelessWidget {
  const _EmptyRanking({required this.watching});

  final bool watching;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        children: [
          Text(
            watching ? l.ligWatchingEmpty : l.buanLeagueEmptyTitle,
            textAlign: TextAlign.center,
            style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
          ),
          if (!watching) ...[
            const SizedBox(height: 4),
            Text(
              l.buanLeagueEmptyMessage,
              textAlign: TextAlign.center,
              style: AppTypography.body(14, color: p.mut),
            ),
          ],
        ],
      ),
    );
  }
}

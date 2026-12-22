import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_skeleton.dart';
import '../view_model/child_league_view_model.dart';
import '../view_model/league_view_model.dart';
import '../widgets/child_league_section.dart';
import '../widgets/league_join.dart';
import '../widgets/league_tiers.dart';
import '../widgets/league_widgets.dart';
import '../widgets/season_countdown.dart';

/// E4 · Haftalık Lig. Canlıda katılım açık rızayla: katılmayan kişi üstte katılım kartını ve başlangıç kademesinin
/// önizlemesini görür; katılan için kapsam sekmeleri ve listenin altında katılım ayarı (ilçe, ayrıl).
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
    final p = context.palette;
    final data = vm.state.dataOrNull;
    final me = vm.me;
    final tabBar = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    const scopes = BuanLeagueScope.values;
    // Lig ucu okunamazsa sayfa açık durmaz ("Yakında" yok).
    return LeaveWhenUnavailable(
      unavailable: vm.soon,
      fallback: Routes.buan,
      child: Scaffold(
        backgroundColor: p.bg,
        body: Stack(
          children: [
            Column(
              children: [
                AppBackHeader(
                  title: l.buanLeagueTitle,
                  trailing: [if (data != null && data.enabled) SeasonCountdown(endsAt: data.seasonEndsAt)],
                ),
                // Sitedeki sıra: önce lig merdiveni (başka ligin sıralaması salt okunur açılır), altında kapsam sekmeleri.
                if (vm.tiers.isNotEmpty && (data?.enabled ?? true))
                  LeagueTierPicker(tiers: vm.tiers, selected: vm.selectedTier, onSelected: vm.setTier),
                if (vm.showScopes && (data?.enabled ?? true))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: SegmentedTabs(
                      labels: [l.buanLeagueScopeGlobal, l.buanLeagueScopeDistrict],
                      index: scopes.indexOf(vm.scope),
                      onChanged: (i) => vm.setScope(scopes[i]),
                    ),
                  ),
                if (vm.scope == BuanLeagueScope.district && data != null && data.districtBrowsable && data.districts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _DistrictButton(vm: vm, districts: data.districts),
                    ),
                  ),
                Expanded(
                  child: ViewStateBuilder<BuanLeague>(
                    state: vm.state,
                    onRetry: vm.load,
                    skeleton: (_) =>
                        MediaQuery.removePadding(context: context, removeTop: true, child: const BuanSkeleton(rows: 7, rowHeight: 52)),
                    builder: (context, league, {required offline}) =>
                        _Content(league: league, offline: offline, bottom: tabBar + (me == null ? 16 : (vm.total == null ? 72 : 88))),
                  ),
                ),
              ],
            ),
            if (me != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: tabBar + 8,
                child: LeagueMeBar(
                  me: me,
                  total: vm.total,
                  subtitle: vm.scope != BuanLeagueScope.global
                      ? null
                      : vm.inPromotion
                      ? l.buanLeagueInPromotion
                      : (data?.pointsToPromotion != null ? l.buanLeagueToPromotion(Fmt.number(data!.pointsToPromotion!)) : null),
                ),
              ),
          ],
        ),
      ),
    );
  }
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
  const _Content({required this.league, required this.offline, required this.bottom});

  final BuanLeague league;
  final bool offline;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<LeagueViewModel>();
    final childVm = context.read<ChildLeagueViewModel>();
    Future<void> refresh() async {
      await Future.wait([vm.refresh(), childVm.load()]);
    }

    final p = context.palette;
    final l = context.l10n;
    final rest = vm.rest;
    final watching = league.watching ? LeagueWatchingCard(joined: vm.joined, onBack: () => vm.setTier(null)) : null;
    final rules = league.promoteTo != null && league.relegateTo != null
        ? l.buanLeagueRules(league.tierName, league.promoteCount, league.promoteTo!, league.relegateCount, league.relegateTo!)
        : l.buanLeagueTierOnly(league.tierName);
    if (!league.enabled) {
      return EmptyState(title: l.buanLeagueOffTitle, message: l.buanLeagueOffMessage);
    }
    // Katılım kartı (canlı): katılmayan için üstte, katılan için listenin altında ayar.
    final Widget? joinCard = switch (league.join) {
      _ when league.watching => null,
      BuanLeagueJoin.joined => null,
      BuanLeagueJoin.notJoined => LeagueJoinCard(league: league),
      final j => LeagueNoticeCard(join: j),
    };
    final settings = league.join == BuanLeagueJoin.joined && !league.districtBrowsable && !league.watching
        ? LeagueMembershipCard(league: league)
        : null;
    if (league.entries.isEmpty) {
      if (watching != null) {
        return RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: EdgeInsets.only(bottom: bottom),
            children: [
              if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
              LeagueRulesCard(text: '$rules\n${l.ligWatchingEmpty}'),
              watching,
            ],
          ),
        );
      }
      if (joinCard == null && settings == null) {
        return EmptyState(title: l.buanLeagueEmptyTitle, message: l.buanLeagueEmptyMessage);
      }
      return RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: EdgeInsets.only(bottom: bottom),
          children: [
            if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
            ?joinCard,
            LeagueRulesCard(text: l.buanLeagueEmptyTitle),
            ?settings,
            ChildLeagueSection(league: league),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
          ?joinCard,
          LeagueRulesCard(text: joinCard != null ? '$rules\n${l.buanLeaguePreview}' : rules),
          ?watching,
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: LeaguePodium(top: vm.podium),
          ),
          Container(
            constraints: BoxConstraints(minHeight: rest.isEmpty ? 0 : 120),
            padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottom),
            decoration: BoxDecoration(
              color: p.sf,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.card)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Satırlardaki sayının ne olduğu: haftalık puan (toplam bakiye değil). Ekran okuyucuda her satır söyler.
                if (rest.isNotEmpty)
                  ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        l.ligWeekPoints,
                        textAlign: TextAlign.end,
                        style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                      ),
                    ),
                  ),
                for (var i = 0; i < rest.length; i++) ...[
                  if (vm.zoneHeaderBefore(i) case final z?) LeagueZoneHeader(zone: z),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: LeagueRow(entry: rest[i]),
                  ),
                ],
                if (settings != null) Padding(padding: const EdgeInsets.only(top: 6), child: settings),
                if (watching == null) ChildLeagueSection(league: league),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

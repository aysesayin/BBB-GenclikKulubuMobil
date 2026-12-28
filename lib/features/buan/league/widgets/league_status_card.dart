import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/league_view_model.dart';
import 'league_join.dart';
import 'league_tiers.dart';
import 'season_countdown.dart';

/// Ekranın tek özet kartı (A tasarımı, 21 Ara 2026): lig adı (dokununca diğer ligler), kalan süre; kişinin sırası, bu
/// haftaki ve toplam puanı; üst lige kalan. Başka lig izlenirken salt okunur olduğunu söyler ve geri döndürür,
/// katılmayana "Lige katıl" düğmesini verir.
class LeagueStatusCard extends StatelessWidget {
  const LeagueStatusCard({super.key, required this.vm, this.league});

  final LeagueViewModel vm;

  /// Ekrandaki sıralama; okunamadıysa null (kart lig seçimi ve geri dönüş için kalır).
  final BuanLeague? league;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final watching = league?.watching ?? vm.watching;
    // Kendi liginde kişinin Genel durumu: İlçe sıralaması açılınca kart değişmez.
    final shown = watching ? league : (vm.standing ?? league);
    final me = watching ? null : shown?.me;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      decoration: BoxDecoration(color: p.buanFill, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Büyük yazıda kalan süre alt satıra iner (WCAG 1.4.4).
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              _TierButton(vm: vm, league: shown),
              if (shown != null) SeasonCountdown(endsAt: shown.seasonEndsAt, color: p.onBuan),
            ],
          ),
          if (watching)
            _Message(
              text: l.ligWatching,
              action: _PaperButton(label: vm.joined ? l.ligBackToMine : l.ligBackToStart, onTap: () => vm.setTier(null)),
            )
          else if (shown?.join == BuanLeagueJoin.notJoined)
            _Message(
              text: l.buanLeaguePreview,
              action: AppButton(
                label: l.buanLeagueJoinCta,
                size: AppButtonSize.medium,
                onPressed: () => openLeagueJoin(context, vm, shown!),
              ),
            )
          else if (shown != null && me != null) ...[
            const SizedBox(height: 10),
            _Stats(
              items: [
                (l.ligRank(me.rank), l.ligRankLabel),
                (Fmt.number(me.points), l.ligThisWeek),
                if (vm.total case final t?) (Fmt.number(t), l.ligTotalLabel),
              ],
            ),
            const SizedBox(height: 14),
            _Goal(vm: vm, league: shown, me: me),
          ],
        ],
      ),
    );
  }
}

/// "Gümüş Lig ⌄": ligler penceresini açar; merdiven gelmediyse yalnız ad.
class _TierButton extends StatelessWidget {
  const _TierButton({required this.vm, required this.league});

  final LeagueViewModel vm;
  final BuanLeague? league;

  Future<void> _pick(BuildContext context) async {
    final order = await pickLeagueTier(context, vm.tiers, vm.selectedTier);
    if (order != null) await vm.setTier(order);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final tiers = vm.tiers;
    final order = league?.shownTier ?? vm.selectedTier;
    final tierName = league?.tierName ?? tiers.where((t) => t.order == order).firstOrNull?.name;
    final name = tierName == null ? l.ligTiersLabel : l.buanLeagueTierOnly(tierName);
    final row = Container(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LeagueEmblem(color: LeagueColors.ofTier(tiers, order)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              name,
              style: AppTypography.body(17, weight: FontWeight.w900, color: p.onBuan),
            ),
          ),
          if (tiers.isNotEmpty) ...[
            const SizedBox(width: 8),
            AppIcon(AppIcons.chevronDown, size: 18, color: p.onBuan, strokeWidth: 2.6),
          ],
        ],
      ),
    );
    if (tiers.isEmpty) return row;
    return Pressable(
      onTap: () => _pick(context),
      scale: PressScale.small,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      semanticLabel: name,
      semanticHint: l.ligTiersHint,
      child: ExcludeSemantics(child: row),
    );
  }
}

/// Sıra · bu hafta · toplam. Çok büyük yazıda yan yana yerine alt alta satırlar.
class _Stats extends StatelessWidget {
  const _Stats({required this.items});

  /// (değer, etiket); ilki (sıra) büyük yazılır.
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget value(int i, double size) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(items[i].$1, maxLines: 1, style: AppTypography.display(size, color: p.onBuan)),
    );
    Widget label(int i) => Text(
      items[i].$2,
      style: AppTypography.body(13, weight: FontWeight.w800, color: p.onBuan),
    );
    if (MediaQuery.textScalerOf(context).scale(10) > 13) {
      return Column(
        children: [
          for (var i = 0; i < items.length; i++)
            MergeSemantics(
              child: Row(
                children: [
                  Flexible(child: value(i, 22)),
                  const SizedBox(width: 8),
                  Expanded(child: label(i)),
                ],
              ),
            ),
        ],
      );
    }
    // Her sütun içeriği kadar geniş: dar telefonda ve Kolay görünümde "toplam puanın" bölünmez.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 8,
      children: [
        for (var i = 0; i < items.length; i++)
          MergeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [value(i, i == 0 ? 38 : 22), const SizedBox(height: 2), label(i)],
            ),
          ),
      ],
    );
  }
}

/// Üst lige kalan: çubuk + "İlk 10 için 820 puan kaldı" + hedef lig. En üst ligde yalnız metin.
class _Goal extends StatelessWidget {
  const _Goal({required this.vm, required this.league, required this.me});

  final LeagueViewModel vm;
  final BuanLeague league;
  final BuanLeagueEntry me;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final style = AppTypography.body(14, weight: FontWeight.w800, color: p.onBuan);
    final to = league.promoteTo;
    if (to == null || league.promoteCount == 0) return Text(l.ligTopTier, style: style);
    final up = vm.inPromotion;
    final left = league.pointsToPromotion;
    final need = me.points + (left ?? 0);
    final next = vm.tiers.where((t) => t.name == to).firstOrNull?.order;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (up || left != null) ...[
          // Süs: oranı alttaki metin söyler.
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: ColoredBox(
              color: p.onBuan.withValues(alpha: .26),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: FractionallySizedBox(
                  widthFactor: up || need <= 0 ? (up ? 1 : 0) : (me.points / need).clamp(0.0, 1.0),
                  child: ColoredBox(color: p.cta, child: const SizedBox(height: 10)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              up
                  ? l.buanLeagueInPromotion
                  : left == null
                  ? l.ligUp(league.promoteCount, to)
                  : l.ligToPromotion(league.promoteCount, Fmt.number(left)),
              style: style,
            ),
            if (up || left != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LeagueEmblem(color: LeagueColors.ofTier(vm.tiers, next), size: 20),
                  const SizedBox(width: 6),
                  Flexible(child: Text(l.buanLeagueTierOnly(to), style: style)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action});

  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 4),
      Text(
        text,
        style: AppTypography.body(14, height: 1.4, color: context.palette.onBuan),
      ),
      const SizedBox(height: 14),
      action,
    ],
  );
}

/// Mor kartın üstünde beyaz düğme.
class _PaperButton extends StatelessWidget {
  const _PaperButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(24);
    return Pressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.paper, borderRadius: radius),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.buttonM.copyWith(color: p.onTile),
          ),
        ),
      ),
    );
  }
}

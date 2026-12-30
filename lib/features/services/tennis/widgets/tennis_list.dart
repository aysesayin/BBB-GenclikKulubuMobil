import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/group_format.dart';
import '../../widgets/registration_notice.dart';
import '../../widgets/svc_format.dart';
import '../../widgets/svc_navigation.dart';
import '../view_model/tennis_view_model.dart';
import 'tennis_hero.dart';

/// Tenis sayfasının içeriği: giriş kartı ([TennisHero]), kort / ders süzgeci (ikisi de varsa) ve tesis kartları (ilçe,
/// kaç programda kayıt açık; her satırda gün/saat, yaş, ücret, kayıt durumu). Satır program sayfasını açar (kort
/// kiralamada saat orada Başvur'la seçilir). [TennisViewModel] üst ağaçtan gelir.
class TennisList extends StatelessWidget {
  const TennisList({super.key, required this.ageGroupId});

  final String? ageGroupId;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TennisViewModel>();
    final l = context.l10n;
    return ViewStateBuilder<List<TennisProduct>>(
      state: vm.state,
      onRetry: vm.load,
      skeleton: (_) => const _Skeleton(),
      empty: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TennisHero(),
          SizedBox(height: 320, child: EmptyState(title: l.tenisEmptyTitle, message: l.tenisEmptyMessage)),
        ],
      ),
      builder: (context, _, {required offline}) {
        final places = vm.places(ageGroupId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
            const TennisHero(),
            if (vm.hasFilter(ageGroupId)) ...[const SizedBox(height: 16), _Filters(vm: vm, ageGroupId: ageGroupId)],
            if (places.isEmpty)
              SizedBox(height: 320, child: EmptyState(title: l.svcSportsEmptyTitle, message: l.svcSportsEmptyMessage))
            else
              for (final place in places) ...[const SizedBox(height: 18), _PlaceCard(place: place)],
          ],
        );
      },
    );
  }
}

/// "Tümü / Kort kiralama / Dersler"; büyük yazıda alt satıra kırılır.
class _Filters extends StatelessWidget {
  const _Filters({required this.vm, required this.ageGroupId});

  final TennisViewModel vm;
  final String? ageGroupId;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final selected = vm.filter(ageGroupId);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in [
          (TennisFilter.all, l.commonAll),
          (TennisFilter.courts, l.tenisFilterCourts),
          (TennisFilter.lessons, l.tenisFilterLessons),
        ])
          FilterPill(
            label: label,
            selected: selected == value,
            height: context.touchTarget,
            onTap: () => vm.setFilter(value),
          ),
      ],
    );
  }
}

/// Tesis kartı: tesis adı, ilçe, kayıt özeti ve programlar.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place});

  final TennisPlace place;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final open = place.items.where((t) => t.open).length;
    final name = place.name.isEmpty ? l.tenisOtherPlace : place.name;
    final br = BorderRadius.circular(AppRadii.lg);
    return DecoratedBox(
      decoration: BoxDecoration(color: p.sf, borderRadius: br, boxShadow: p.cardShadow),
      child: ClipRRect(
        borderRadius: br,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Semantics(
                header: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UnbrokenText(name, style: AppTypography.display(19, color: p.ink, height: 1.2)),
                    const SizedBox(height: 3),
                    _PlaceSummary(district: place.district, open: open),
                  ],
                ),
              ),
            ),
            for (var i = 0; i < place.items.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: p.line),
              _ProductRow(item: place.items[i]),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

/// "Osmangazi · 3 programda kayıt açık": ilçe konum işaretiyle, kayıt özeti açıkken yeşil.
class _PlaceSummary extends StatelessWidget {
  const _PlaceSummary({required this.district, required this.open});

  final String district;
  final int open;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Row(
      children: [
        if (district.isNotEmpty) ...[
          AppIcon(AppIcons.pin, size: 13, color: p.mut, strokeWidth: 2.4),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                if (district.isNotEmpty) TextSpan(text: '$district · '),
                TextSpan(
                  text: open > 0 ? l.tenisOpenCount('$open') : l.tenisNoneOpen,
                  style: open > 0 ? TextStyle(color: p.successText) : null,
                ),
              ],
            ),
            style: AppTypography.body(12.5, weight: FontWeight.w800, color: p.mut),
          ),
        ),
      ],
    );
  }
}

/// Program satırı: ikon karosu, ad, "Açık Kort · 18+ yaş · Saatlik", "15 Ara Sal · 08:00–22:00", kayıt rozeti;
/// sağda ücret ve birimi. Dokununca program sayfası.
class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.item});

  final TennisProduct item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final slot = switch (item.slotMinutes) {
      null => '',
      60 => l.tenisHourly,
      final m => l.tenisSlotMinutes('$m'),
    };
    final kind = [
      if (trLower(item.category) != trLower(item.name)) item.category,
      GroupFormat.ages(l, item.minAge, item.maxAge),
      slot,
    ].where((s) => s.isNotEmpty).join(' · ');
    final first = kind.isNotEmpty ? kind : (item.subtitle == item.name ? '' : item.subtitle);
    final when = _when(context);
    final (badge, live) = _badge(context);
    final price = item.price == null ? null : SvcFmt.price(context, item.price!);
    final unit = price == null || item.price! <= 0 ? '' : SvcFmt.unit(context, item.priceUnit);
    return Pressable(
      onTap: () => openProgram(context, item.itemId),
      semanticLabel: [item.name, first, when, ?badge, ?price, unit].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(
                icon: AppIcons.tennis,
                color: SvcFmt.tile(p, item.tile),
                size: easy ? 56 : 44,
                radius: easy ? 18 : 14,
                iconSize: easy ? 28 : 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UnbrokenText(item.name, style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: p.ink, height: 1.3)),
                    if (first.isNotEmpty)
                      Text(first, style: AppTypography.body(easy ? 14 : 12.5, weight: FontWeight.w700, color: p.mut, height: 1.35)),
                    if (when.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          AppIcon(AppIcons.clock, size: easy ? 15 : 13, color: p.mut, strokeWidth: 2.4),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(when, style: AppTypography.body(easy ? 14 : 12.5, weight: FontWeight.w800, color: p.ink, height: 1.35)),
                          ),
                        ],
                      ),
                    ],
                    if (badge != null) ...[
                      const SizedBox(height: 7),
                      _Badge(label: badge, live: live),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (price != null)
                    Text(price, maxLines: 1, softWrap: false, style: AppTypography.number(easy ? 19 : 17, color: p.ink)),
                  if (unit.isNotEmpty) Text(unit, style: AppTypography.body(easy ? 13 : 11, weight: FontWeight.w800, color: p.mut)),
                  const SizedBox(height: 6),
                  AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "15 Ara Sal · 08:00–22:00": tek günlük programda tarih, değilse günler (yedi gün birden "Her gün").
  String _when(BuildContext context) {
    final a = item.firstDay, b = item.lastDay;
    final single = a != null && b != null && DateUtils.isSameDay(a, b);
    final day = single
        ? Fmt.pattern('d MMM E', Localizations.localeOf(context).toString()).format(a).replaceAll('.', '')
        : item.weekdays.toSet().length == DateTime.daysPerWeek
        ? context.l10n.tenisEveryDay
        : GroupFormat.days(context, item.weekdays);
    return [day, GroupFormat.time(item.start, item.end)].where((s) => s.isNotEmpty).join(' · ');
  }

  /// Açıkken yeşil "Kayıt açık · son gün 16 Ara" (seansla satılmayanda az yer kaldıysa "3 yer kaldı"); diğer durumlar gri.
  (String?, bool) _badge(BuildContext context) {
    final l = context.l10n;
    final reg = item.registration;
    if (item.open) {
      final left = item.remaining;
      if (!item.sessionSale && left != null && left > 0 && left <= 5) return (l.tenisSpotsLeft(Fmt.number(left)), true);
      final end = reg?.salesEnd;
      if (end == null) return (l.tenisOpen, true);
      final date = Fmt.pattern('d MMM', Localizations.localeOf(context).toString()).format(end.toLocal()).replaceAll('.', '');
      return (l.tenisOpenUntil(date), true);
    }
    return (registrationBadge(context, reg), false);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.live});

  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: live ? p.successSoft : p.sf2, borderRadius: BorderRadius.circular(11)),
      child: Text(label, style: AppTypography.body(11.5, weight: FontWeight.w900, color: live ? p.successText : p.ink, height: 1.5)),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SkeletonBox(height: TennisHero.minHeight, radius: AppRadii.lg),
            SizedBox(height: 18),
            SkeletonBox(height: 280, radius: AppRadii.lg),
          ],
        ),
      );
}

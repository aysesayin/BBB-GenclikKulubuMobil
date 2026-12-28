import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/sport_photos.dart';
import '../../widgets/group_format.dart';
import '../../widgets/registration_notice.dart';
import '../../widgets/svc_format.dart';
import '../../widgets/svc_navigation.dart';
import '../view_model/tennis_view_model.dart';

/// Tenis sayfasının içeriği: tenis fotoğraflı giriş kartı, altında tesis fotoğraflı kartlar (kaç programda kayıt açık)
/// ve her kartta programlar (gün/saat, yaş, ücret, kayıt durumu). Satır program sayfasını açar (kort kiralamada saat
/// orada Başvur'la seçilir). [TennisViewModel] üst ağaçtan gelir.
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
          const _Hero(),
          SizedBox(height: 320, child: EmptyState(title: l.tenisEmptyTitle, message: l.tenisEmptyMessage)),
        ],
      ),
      builder: (context, _, {required offline}) {
        final places = vm.places(ageGroupId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
            const _Hero(),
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

/// Giriş kartı: tenis fotoğrafı (top üstte görünür), altta koyu degrade üstünde başlık ve kısa açıklama.
class _Hero extends StatelessWidget {
  const _Hero();

  static const _height = 168.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Canlıda gömülü fotoğraf yok (ortak karar 0048): kart düz zeminde, yazı degrade üstünde aynen okunur.
    final photo = SportPhotos.of(sport: 'tenis');
    final br = BorderRadius.circular(AppRadii.lg);
    return Semantics(
      container: true,
      label: '${l.tenisHeroTitle}. ${l.tenisHeroBody}',
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: br,
          // Büyük yazıda kart yazıya göre uzar (metin hep altta); fotoğraf ve degrade kartı doldurur.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _height),
            child: Stack(
              alignment: AlignmentDirectional.bottomStart,
              children: [
                Positioned.fill(
                  child: photo == null
                      ? ColoredBox(color: SvcFmt.tile(p, 5))
                      : LayoutBuilder(
                          builder: (context, c) => Image.asset(
                            photo,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, 0.9),
                            cacheWidth: imageCacheWidth(context, width: c.maxWidth, height: c.maxHeight),
                            errorBuilder: (_, _, _) => ColoredBox(color: SvcFmt.tile(p, 5)),
                          ),
                        ),
                ),
                // Yazının altı en az %72 koyu: beyaz metin fotoğrafın açık yerinde de ≥ 4,5:1 (WCAG 1.4.3).
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x14000000), Color(0x8C000000), Color(0xD9000000)],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 40, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.tenisHeroTitle, style: AppTypography.display(24, color: Colors.white, height: 1.1)),
                      const SizedBox(height: 4),
                      Text(
                        l.tenisHeroBody,
                        style: AppTypography.body(13, weight: FontWeight.w700, color: Colors.white, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tesis kartı: fotoğraf (sol altta ilçe), tesis adı, kayıt özeti ve programlar.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place});

  final TennisPlace place;

  static const _photoHeight = 132.0;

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
            if (place.id.isNotEmpty)
              ExcludeSemantics(
                child: SizedBox(
                  height: _photoHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _PlacePhoto(url: place.imageUrl, height: _photoHeight),
                      if (place.district.isNotEmpty)
                        PositionedDirectional(start: 12, bottom: 12, child: _DistrictChip(district: place.district)),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Semantics(
                header: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UnbrokenText(name, style: AppTypography.display(19, color: p.ink, height: 1.2)),
                    const SizedBox(height: 3),
                    Text(
                      open > 0 ? l.tenisOpenCount('$open') : l.tenisNoneOpen,
                      style: AppTypography.body(12.5, weight: FontWeight.w800, color: open > 0 ? p.successText : p.mut),
                    ),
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

class _DistrictChip extends StatelessWidget {
  const _DistrictChip({required this.district});

  final String district;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 10, 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIcon(AppIcons.pin, size: 13, color: Color(0xFF1F1D2B), strokeWidth: 2.4),
            const SizedBox(width: 4),
            Text(district, style: AppTypography.body(12, weight: FontWeight.w900, color: const Color(0xFF1F1D2B))),
          ],
        ),
      );
}

/// Tesis fotoğrafı; yoksa ya da yüklenemezse tenis fotoğrafı (canlıda kurum logosu, ortak karar 0048).
class _PlacePhoto extends StatelessWidget {
  const _PlacePhoto({required this.url, required this.height});

  final String? url;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final cacheWidth = imageCacheWidth(context, width: c.maxWidth, height: height);
          final photo = SportPhotos.of(sport: 'tenis');
          final Widget fallback =
              photo == null ? const BrandPlaceholder(logoSize: 40) : Image.asset(photo, fit: BoxFit.cover, cacheWidth: cacheWidth);
          final u = url;
          if (u == null) return fallback;
          return CachedNetworkImage(
            imageUrl: u,
            fit: BoxFit.cover,
            memCacheWidth: cacheWidth,
            fadeInDuration: const Duration(milliseconds: 150),
            placeholder: (_, _) => ColoredBox(color: context.palette.sf2),
            errorWidget: (_, _, _) => fallback,
          );
        },
      );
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
      if (item.category.isNotEmpty && item.category != item.name) item.category,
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

  /// "15 Ara Sal · 08:00–22:00": tek günlük programda tarih, değilse günler.
  String _when(BuildContext context) {
    final a = item.firstDay, b = item.lastDay;
    final single = a != null && b != null && DateUtils.isSameDay(a, b);
    final day = single
        ? Fmt.pattern('d MMM E', Localizations.localeOf(context).toString()).format(a).replaceAll('.', '')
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
            SkeletonBox(height: _Hero._height, radius: AppRadii.lg),
            SizedBox(height: 18),
            SkeletonBox(height: _PlaceCard._photoHeight + 150, radius: AppRadii.lg),
          ],
        ),
      );
}

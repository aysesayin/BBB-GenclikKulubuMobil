import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/events/event_item.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/registration_notice.dart';
import '../../services/widgets/staff_only_parts.dart';
import 'discover_palette.dart';
import 'event_format.dart';
import 'events_icons.dart';
import 'sport_photos.dart';

/// G1 etkinlik kartı: 110 px üst bant (kapak görseli / tür fotoğrafı, yoksa renkli) + başlık, yer, kontenjan çubuğu + metin, etiketler (check-in kazancı dahil).
class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, required this.onTap});

  final EventItem event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final buan = event.checkInBuan ?? 0;
    final badge = registrationBadge(context, event.registration);
    final staffOnly = event.registration?.staffOnly ?? false;
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      radius: AppRadii.card,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Banner(event: event),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: AppTypography.body(16, weight: FontWeight.w900, height: 1.25, color: p.ink),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    AppIcon(AppIcons.pinSimple, size: 14, color: p.mut, strokeWidth: 2.4),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        event.placeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(13, color: p.mut),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _Capacity(event: event),
                if (event.tags.isNotEmpty || buan > 0 || badge != null || staffOnly) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      // Personele özel program (ortak karar 0078; site `ProgramPersonelEtiketi`).
                      if (staffOnly) const StaffOnlyTag(fontSize: 11),
                      if (badge != null) _Tag(label: badge),
                      for (final t in event.tags) _Tag(label: _tagText(context.l10n, t)),
                      // Tasarımda check-in kazancı etiketlerden biridir ("Check-in +300 BUAN").
                      if (buan > 0) _Tag(label: context.l10n.eventCheckInTag(Fmt.number(buan))),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartın üst bandı. Kapak görseli (panelden yüklenen) ya da gömülü fotoğraf (`SportPhotos`: spor dalı, yoksa
/// etkinlik kategorisi) varsa fotoğraf; ikisi de yoksa renkli zemin + dalga + ikon. Görsel yüklenirken / açılamazsa
/// fotoğraf ya da renkli bant yer tutar. Canlıda gömülü fotoğraf ve bant yerine kurum logosu ([BrandPlaceholder],
/// ortak karar 0048).
class _Banner extends StatelessWidget {
  const _Banner({required this.event});

  final EventItem event;

  static const _height = 110.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget band = ApiConfig.isLive ? const BrandPlaceholder(logoSize: 44) : _Band(event: event);
    final photo = SportPhotos.of(sport: event.sport, icon: event.icon, category: event.categoryLabel);
    final url = event.coverUrl;
    Widget? image;
    if (url != null || photo != null) {
      final cacheWidth = imageCacheWidth(context, height: _height);
      final local = photo == null
          ? band
          : Image.asset(
              photo,
              fit: BoxFit.cover,
              cacheWidth: cacheWidth,
              excludeFromSemantics: true,
              // İlk kare çözülene kadar boş kalmaz, renkli bant görünür.
              frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : band,
              errorBuilder: (_, _, _) => band,
            );
      image = url == null
          ? local
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: cacheWidth,
              placeholder: (_, _) => local,
              errorWidget: (_, _, _) => local,
            );
    }
    return SizedBox(
      height: _height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          image ?? band,
          // Fotoğrafın üstü ve altı hafifçe koyulaşır: etiketler her fotoğrafta seçilsin.
          if (image != null)
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x33000000), Color(0x00000000), Color(0x4D000000)],
                  ),
                ),
              ),
            ),
          PositionedDirectional(start: 14, top: 14, child: TagBadge(label: event.categoryLabel, fontSize: 12)),
          PositionedDirectional(
            start: 14,
            bottom: 14,
            child: TagBadge(
              label: EventFormat.cardWhen(context, event.startsAt, event.endsAt),
              fontSize: 12,
              background: p.paper.withValues(alpha: .9),
              foreground: p.onTile,
            ),
          ),
        ],
      ),
    );
  }
}

/// Görselsiz bant: ton zemin + açık dalga + sağda ikon.
class _Band extends StatelessWidget {
  const _Band({required this.event});

  final EventItem event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final wave =
        '<svg viewBox="0 0 353 110" preserveAspectRatio="none"><path d="M-20 110 C60 40 130 80 190 50 S300 20 380 60 L380 110 Z" '
        'fill="${p.paper.hex}" fill-opacity=".35"/></svg>';
    return ColoredBox(
      color: paletteColor(p, event.tone),
      child: Stack(
        children: [
          Positioned.fill(child: SvgArt(wave, fit: BoxFit.fill)),
          PositionedDirectional(
            end: 22,
            top: 0,
            bottom: 0,
            child: Center(child: AppIcon(EventIcons.forKey(event.icon), size: 54, color: p.onTile, strokeWidth: 1.8)),
          ),
        ],
      ),
    );
  }
}

class _Capacity extends StatelessWidget {
  const _Capacity({required this.event});

  final EventItem event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final full = event.isFull;
    final bar = full ? p.hotFill : (event.isLow ? p.cta : p.primary);
    final textColor = full || event.isLow ? p.pinkT : p.mut;
    // Dolmak üzere olduğu yalnız renkle değil "az kaldı" yazısıyla da belli olur (WCAG 1.4.1).
    final low = !full && event.isLow;
    final label = full ? l.eventCapacityFull : '${event.attendeeCount}/${event.capacity}${low ? ' · ${l.a11yEventsFewLeft}' : ''}';
    return Semantics(
      label: [l.eventCapacitySemantics(event.attendeeCount, event.capacity), if (low) l.a11yEventsFewLeft].join(', '),
      excludeSemantics: !full,
      child: Row(
        children: [
          Expanded(
            child: AppProgressBar(value: event.fillRatio, color: bar, height: 8, semanticsValue: label),
          ),
          const SizedBox(width: 10),
          Text(label, style: AppTypography.number(12, color: textColor)),
        ],
      ),
    );
  }
}

/// Uygulamanın kendi koyduğu iki etiket (`ContentMappers`) ekranın dilinde; panelden gelen etiket olduğu gibi.
String _tagText(AppLocalizations l, String tag) => switch (tag) {
  'Ücretsiz' => l.eventFree,
  'DOLU' => l.eventCapacityFull,
  _ => tag,
};

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Büyük yazıda etiket yazıyla birlikte uzar, kesilmez (WCAG 1.4.4).
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(12)),
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          style: AppTypography.body(11, weight: FontWeight.w900, color: p.ink),
        ),
      ),
    );
  }
}

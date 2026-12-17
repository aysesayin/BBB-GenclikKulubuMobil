import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/places/place.dart';
import '../../../l10n/l10n.dart';
import '../../map/widgets/map_icons.dart';

/// "Burada yapabileceklerin" satırı: renkli zemin + 44 px ikon karosu + başlık + BUAN rozeti / ok.
class PlaceActionRow extends StatelessWidget {
  const PlaceActionRow({super.key, required this.action, required this.onTap});

  final PlaceAction action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color bg, Color tile, Color onTileColor, String icon) = switch (action.type) {
      PlaceActionType.checkin => (p.purS, p.buanFill, p.onBuan, MapIcons.qr),
      PlaceActionType.opportunity => (p.pinkS, p.hotFill, p.onHot, MapIcons.tag),
      PlaceActionType.event => (p.tealS, p.primary, p.onTile, MapIcons.calendar),
      PlaceActionType.task || PlaceActionType.unknown => (p.yelS, p.cta, p.onCta, AppIcons.sparkle),
    };
    final buan = action.buan;
    final card = DecoratedBox(
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 22, color: onTileColor),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(action.title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink))),
            const SizedBox(width: 8),
            if (buan != null && buan > 0)
              BuanPointsBadge(points: buan, minWidth: 60, height: 28)
            else
              AppIcon(AppIcons.chevronRight, size: 18, color: p.ink, strokeWidth: 2.4),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return Pressable(onTap: onTap, borderRadius: BorderRadius.circular(20), child: card);
  }
}

/// Bölüm başlığı (Baloo 20) + içerik.
class PlaceSection extends StatelessWidget {
  const PlaceSection({super.key, required this.title, required this.child, this.gap = 8});

  final String title;
  final Widget child;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: AppTypography.display(20, color: context.palette.ink))),
          SizedBox(height: gap),
          child,
        ],
      );
}

/// Çalışma saatleri tablosu (gün · saat / "Kapalı").
class PlaceHoursTable extends StatelessWidget {
  const PlaceHoursTable({super.key, required this.hours});

  final List<PlaceHours> hours;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      children: [
        for (var i = 0; i < hours.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(
              children: [
                Expanded(child: Text(hours[i].days, style: AppTypography.body(14, color: p.mut))),
                const SizedBox(width: 12),
                Text(
                  hours[i].closed || hours[i].hours == null ? l.placeClosed : hours[i].hours!,
                  style: AppTypography.number(14, color: p.ink),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// İletişim satırları: tür ikonu + etiket (yoksa tür adı) + değer. Bağlantısı olan satır (telefon, e-posta, web,
/// WhatsApp) dokununca [onOpen] ile açılır; faks ve "diğer" düz metindir.
class PlaceContacts extends StatelessWidget {
  const PlaceContacts({super.key, required this.contacts, required this.onOpen});

  final List<PlaceContact> contacts;
  final ValueChanged<PlaceContact> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < contacts.length; i++) ...[
        if (i > 0) const SizedBox(height: 8),
        _ContactRow(contact: contacts[i], onTap: contacts[i].link == null ? null : () => onOpen(contacts[i])),
      ],
    ],
  );
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onTap});

  final PlaceContact contact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (String icon, String typeName) = switch (contact.type) {
      PlaceContactType.phone => (AppIcons.call, l.placeContactPhone),
      PlaceContactType.mobile => (AppIcons.phone, l.placeContactMobile),
      PlaceContactType.fax => (AppIcons.printer, l.placeContactFax),
      PlaceContactType.email => (AppIcons.mail, l.placeContactEmail),
      PlaceContactType.web => (AppIcons.globe, l.placeContactWeb),
      PlaceContactType.whatsapp => (AppIcons.chat, l.placeContactWhatsapp),
      PlaceContactType.other => (AppIcons.info, l.placeContactOther),
    };
    final title = contact.label ?? typeName;
    final label = '$title: ${contact.value}';
    final row = DecoratedBox(
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(12)),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 20, color: p.ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                  Text(contact.value, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              AppIcon(AppIcons.chevronRight, size: 18, color: p.ink, strokeWidth: 2.4),
            ],
          ],
        ),
      ),
    );
    // Bağlantısız satır (faks, "diğer") düz metin: düğme değil.
    if (onTap == null) return Semantics(label: label, excludeSemantics: true, child: row);
    return Pressable(onTap: onTap, borderRadius: BorderRadius.circular(16), semanticLabel: label, child: ExcludeSemantics(child: row));
  }
}

/// Olanak çipleri (34 px, zemin rengi).
class PlaceAmenities extends StatelessWidget {
  const PlaceAmenities({super.key, required this.amenities});

  final List<String> amenities;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final a in amenities)
          // Büyük yazıda çip yazıyla birlikte uzar, kesilmez (WCAG 1.4.4).
          Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(17)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(a, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink)))]),
          ),
      ],
    );
  }
}

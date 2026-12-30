import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/facility.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/registration_notice.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../../widgets/svc_navigation.dart';

/// Havuz metin biçimleri: yaş sınırı, gün aralığı, alt satır.
abstract final class PoolFmt {
  /// "6–13 yaş", "13+ yaş", "15 yaşa kadar"; sınır yoksa "Her yaş".
  static String age(AppLocalizations l, int? min, int? max) => switch ((min, max)) {
        (final a?, final b?) => l.havuzAgeRange('$a', '$b'),
        (final a?, null) => l.havuzAgeFrom('$a'),
        (null, final b?) => l.havuzAgeUntil('$b'),
        _ => l.havuzAgeAny,
      };

  /// 1 = Pazartesi … 7 = Pazar. Ardışık günler "Cmt–Paz", "Sal–Paz"; diğerleri "Sal, Per".
  static String days(BuildContext c, List<int> weekdays) {
    if (weekdays.isEmpty) return '';
    final f = Fmt.pattern('E', Localizations.localeOf(c).toString());
    String name(int d) => f.format(DateTime(2024, 1, d)).replaceAll('.', ''); // 1 Ocak 2024 Pazartesi.
    final consecutive = weekdays.length > 1 && weekdays.last - weekdays.first == weekdays.length - 1;
    return consecutive ? '${name(weekdays.first)}–${name(weekdays.last)}' : weekdays.map(name).join(', ');
  }

  /// "13+ yaş · Sal–Cum · 20:00 · Kadınlar"; bilgi yoksa (mock) etiketler. Tesissiz programda başta yeri yazar.
  static String meta(BuildContext c, ServiceItem i) {
    final l = c.l10n;
    final parts = [
      if (i.minAge != null || i.maxAge != null) age(l, i.minAge, i.maxAge),
      days(c, i.weekdays),
      i.startTime,
      if (i.genderOnly == 'KADIN') l.havuzWomenOnly,
      if (i.genderOnly == 'ERKEK') l.havuzMenOnly,
    ].where((s) => s.isNotEmpty).toList();
    return [if (i.place.isNotEmpty) i.place, ...(parts.isEmpty ? i.tags : parts)].join(' · ');
  }
}

/// Program sayfasını açar: seansla satılan kalem → seans ekranı; dönemlik ya da antrenörün seçtiği → program sayfası
/// (gruplar, kayıt durumu, Başvur). Canlıda dönemlik programın takviminde seans olmadığı için seans ekranı boş kalır.
void openPoolItem(BuildContext context, ServiceItem item) {
  if (item.sessionSale) return openSessions(context, item.id);
  context.push(Routes.event(item.id));
}

/// Havuz hizmet satırı: pastel ikon karosu + kısa ad + yaş/gün satırı + yer ya da kayıt rozeti; sağda ücret.
/// Kolay Mod: 64 px karo ve daha büyük başlık.
class PoolServiceRow extends StatelessWidget {
  const PoolServiceRow({super.key, required this.item});

  final ServiceItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final br = BorderRadius.circular(AppRadii.tile);
    final meta = PoolFmt.meta(context, item);
    final reg = item.registration;
    final left = item.remaining;
    final full = reg?.occupancy == Occupancy.full;
    // Kayıt açıkken kalan yer yeşil; diğer durumlar (açılacak, dolu, antrenör seçer, kapalı) gri rozet.
    final spots = item.registrationOpen && !full && left != null && left > 0 ? l.havuzRemaining(Fmt.number(left)) : null;
    final badge = spots == null ? registrationBadge(context, reg) : null;
    final unit = SvcFmt.unit(context, item.priceUnit);
    final price = SvcFmt.price(context, item.price);
    return Pressable(
      onTap: () => openPoolItem(context, item),
      borderRadius: br,
      semanticLabel: [item.displayTitle, meta, ?spots, ?badge, price, if (!item.isFree) unit].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(color: p.sf, borderRadius: br),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconTile(
                  icon: SvcIcons.of(item.icon),
                  color: item.invited ? p.sf2 : SvcFmt.tile(p, item.tile),
                  size: easy ? 64 : 48,
                  radius: easy ? 20 : 16,
                  iconSize: easy ? 30 : 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UnbrokenText(item.displayTitle, style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: p.ink)),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        UnbrokenText(meta, style: AppTypography.body(easy ? 14 : 12, weight: FontWeight.w700, color: p.mut, height: 1.35)),
                      ],
                      if (spots != null || badge != null) ...[
                        const SizedBox(height: 5),
                        _Badge(
                          label: spots ?? badge!,
                          color: spots != null ? p.successSoft : p.sf2,
                          textColor: spots != null ? p.successText : p.ink,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(price, maxLines: 1, softWrap: false, style: AppTypography.number(easy ? 19 : 17, color: p.ink)),
                    if (!item.isFree && unit.isNotEmpty)
                      Text(unit, style: AppTypography.body(easy ? 13 : 11, weight: FontWeight.w800, color: p.mut)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, required this.textColor});

  final String label;
  final Color color, textColor;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 22),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
        child: Text(label, style: AppTypography.body(11, weight: FontWeight.w900, color: textColor, height: 1.5)),
      );
}

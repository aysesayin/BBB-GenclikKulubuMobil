import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/services/program_application.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/group_format.dart';
import '../../services/widgets/group_parts.dart';
import 'event_format.dart';
import 'events_icons.dart';

/// Ş1 · Program / etkinlik özeti: tek beyaz kartta ince çizgilerle ayrılmış 2×2 alan (tarih, yaş, günler ya da saat,
/// ücret); her alanda turkuaz ikon kutusu, küçük etiket, kalın değer.
class EventFactsCard extends StatelessWidget {
  const EventFactsCard({super.key, required this.event});

  final EventDetail event;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _hasTime(DateTime d) => d.hour != 0 || d.minute != 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final e = event;
    final loc = Localizations.localeOf(context).languageCode;
    final end = e.endsAt;
    final multiDay = end != null && !_sameDay(e.startsAt, end);
    final time = [
      if (_hasTime(e.startsAt)) Fmt.time(e.startsAt, loc),
      if (end != null && _hasTime(end) && end.isAfter(e.startsAt)) Fmt.time(end, loc),
    ].join('–');
    // Gruplu programda programın günü, saati ve ders sayısı tüm grupların toplamıdır (ör. "Sal-Per-Cmt-Paz · 09:00–18:00
    // · 14 ders"); kişi ise yalnız kendi grubunun derslerine gelir. Bu yüzden gruplardan: "Sal-Per ya da Cmt-Paz",
    // "Saat gruba göre", "Gruba göre 6–8 ders".
    final groups = e.groups;
    final groupDays = GroupFormat.dayOptions(context, groups);
    final days = groupDays.isNotEmpty ? groupDays : GroupFormat.days(context, e.days);
    final dayTime = groupDays.isNotEmpty ? GroupFormat.timeSummary(l, groups) : time;
    final lessons = groups.isNotEmpty
        ? GroupFormat.lessonCount(l, groups)
        : e.lessonCount > 0
        ? l.pdLessonCount(e.lessonCount)
        : null;
    final ages = groups.where((g) => g.minAge != null || g.maxAge != null).map((g) => (g.minAge, g.maxAge)).toSet();
    final facts = [
      if (multiDay)
        _Fact(AppIcons.calendar, l.pdDate, EventFormat.detailWhen(context, e.startsAt, end), lessons)
      else
        _Fact(AppIcons.calendar, l.pdDate, EventFormat.dayMonth(context, e.startsAt), Fmt.pattern('EEEE', loc).format(e.startsAt)),
      _Fact(EventIcons.age, l.pdAge, _age(l), e.ageNote ?? (ages.length > 1 ? l.pbAgeGroups(ages.length) : null)),
      // Tek günlükte gün tarihin altında yazıyor: yalnız saat.
      if (multiDay && days.isNotEmpty)
        _Fact(AppIcons.clock, l.pdDays, days, dayTime.isEmpty ? null : dayTime)
      else if (time.isNotEmpty)
        _Fact(AppIcons.clock, l.pdTime, time, null),
      _Fact(EventIcons.ticket, l.pdPrice, e.price > 0 ? Fmt.currency(e.price) : l.eventFree, e.priceNote),
    ];
    final line = BorderSide(color: p.line, width: 1.5);
    return Container(
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(20),
        border: Border.fromBorderSide(line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < facts.length; i += 2)
            DecoratedBox(
              decoration: BoxDecoration(border: i > 0 ? Border(top: line) : null),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: facts[i]),
                    VerticalDivider(width: 1.5, thickness: 1.5, color: p.line),
                    Expanded(child: i + 1 < facts.length ? facts[i + 1] : const SizedBox.shrink()),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _age(AppLocalizations l) => switch ((event.ageMin, event.ageMax)) {
    (final int min, final int max) => l.eventAgeRange(min, max),
    (final int min, null) => l.eventAgeMin(min),
    _ => l.eventAgeAll,
  };
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.label, this.value, this.sub);

  final String icon, label, value;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      label: [label, value, ?sub].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(9)),
                  alignment: Alignment.center,
                  child: AppIcon(icon, size: 16, color: p.teal, strokeWidth: 2.4),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(value, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.25)),
            if (sub != null && sub!.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(sub!, style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut, height: 1.3)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tesis satırı ("Tesis ve ulaşım" içinde): ad, not, dokununca tesis sayfası.
class EventPlaceRow extends StatelessWidget {
  const EventPlaceRow({super.key, required this.name, this.note, this.onTap});

  final String name;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final row = Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.center,
            child: AppIcon(AppIcons.pin, size: 20, color: p.teal),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                if (note != null && note!.isNotEmpty) Text(note!, style: AppTypography.body(13, color: p.mut)),
              ],
            ),
          ),
          if (onTap != null) AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
        ],
      ),
    );
    final br = BorderRadius.circular(14);
    final box = DecoratedBox(decoration: BoxDecoration(color: p.bg, borderRadius: br), child: row);
    if (onTap == null) return box;
    return Pressable(onTap: onTap, borderRadius: br, semanticLabel: l.eventOpenPlace(name), child: box);
  }
}

/// Dönemlik programın grupları ("seans"): yaş aralıkları farklıysa yaşa göre bölümlü; her kartta saat bloğu, günler,
/// "Haftada 2 gün · 8 ders" ve kalan yer. Sayfada seçilmez (önce kişi, sonra seans: "Kimin için?" penceresinde);
/// [fitsFor] verildiyse kartın altında aileden kime uyduğu ("Uygun: Sen, Elif").
class EventGroupsSection extends StatelessWidget {
  const EventGroupsSection({super.key, required this.groups, this.fitsFor});

  final List<ApplicationGroup> groups;
  final String? Function(ApplicationGroup group)? fitsFor;

  /// Seçilebilir seans: dolu değil ya da bekleme listesi açık.
  static bool selectable(ApplicationGroup g) => !g.isFull || g.waitlistOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.pdGroupsTitle, style: AppTypography.display(20, color: p.ink)),
        ),
        const SizedBox(height: 4),
        Text(l.pdGroupsCount(groups.length), style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
        const SizedBox(height: 12),
        GroupsByAge(
          groups: groups,
          itemBuilder: (g) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: EventGroupCard(group: g, fits: fitsFor?.call(g)),
          ),
        ),
      ],
    );
  }
}

/// Seans kartı: saat bloğu, ad, ritim, ilk ders, kalan yer. [radio] → seçilebilir ("Kimin için?" penceresinde);
/// [fits] → altta yeşil "Uygun: Elif".
class EventGroupCard extends StatelessWidget {
  const EventGroupCard({super.key, required this.group, this.onTap, this.selected = false, this.radio = false, this.fits});

  final ApplicationGroup group;
  final VoidCallback? onTap;
  final bool selected, radio;
  final String? fits;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final g = group;
    final title = GroupFormat.heading(context, g);
    final sub = GroupFormat.rhythm(l, g);
    final first = g.lessonDates.firstOrNull;
    final br = BorderRadius.circular(18);
    final card = AnimatedContainer(
      duration: AppDurations.chip,
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      decoration: BoxDecoration(
        color: selected ? p.tealS : p.bg,
        borderRadius: br,
        border: Border.all(color: selected ? p.teal : (radio ? p.line : p.bg), width: 2),
      ),
      child: Row(
        children: [
          GroupTimeBlock(group: g),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
                ],
                if (first != null)
                  Text(
                    l.pdFirstLesson(EventFormat.dayMonth(context, first)),
                    style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
                  ),
                if ((g.note ?? '').isNotEmpty) Text(g.note!, style: AppTypography.body(12, weight: FontWeight.w600, color: p.mut)),
                if (fits != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: p.successSoft, borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(AppIcons.check, size: 12, color: p.successText, strokeWidth: 3),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(fits!, style: AppTypography.body(12, weight: FontWeight.w900, color: p.successText)),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          SpotsBadge(left: g.left, waitlistOpen: g.waitlistOpen),
          if (radio) ...[const SizedBox(width: 10), _Radio(on: selected, enabled: onTap != null)],
        ],
      ),
    );
    if (!radio) return fits == null ? card : Semantics(label: fits, child: card);
    final ages = GroupFormat.ages(l, g.minAge, g.maxAge);
    final label = [ages, title, GroupFormat.time(g.start, g.end), sub, ?fits].where((s) => s.isNotEmpty).join(', ');
    // Radyo durumu düğmenin kendi düğümünde (dıştan Semantics ile sarmak Pressable'da işe yaramaz) (WCAG 4.1.2).
    return Pressable(
      onTap: onTap,
      borderRadius: br,
      haptic: PressHaptic.selection,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: label,
      child: ExcludeSemantics(child: Opacity(opacity: onTap == null && !selected ? .55 : 1, child: card)),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.on, required this.enabled});

  final bool on, enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppDurations.chip,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? p.teal : p.sf,
        border: Border.all(color: on ? p.teal : p.borderStrong, width: 2),
      ),
      alignment: Alignment.center,
      child: on ? AppIcon(AppIcons.check, size: 14, color: p.sf, strokeWidth: 3.2) : null,
    );
  }
}

/// Alt çubukta takvim düğmesi yerine ücret (çok günlü programda): "Ücret / ₺1.500".
class EventPriceLabel extends StatelessWidget {
  const EventPriceLabel({super.key, required this.price});

  final num price;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final value = price > 0 ? Fmt.currency(price) : l.eventFree;
    return Semantics(
      label: '${l.pdPrice}: $value',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56, maxWidth: 130),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.pdPrice, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, maxLines: 1, style: AppTypography.display(22, color: p.ink))),
          ],
        ),
      ),
    );
  }
}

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

/// Program / etkinlik özeti tek kartta: tarih, gün ve saat, yaş, ücret iki sütunda; altında kontenjan ve yer.
class EventFactsCard extends StatelessWidget {
  const EventFactsCard({super.key, required this.event, this.showCapacity = true, this.onPlace});

  final EventDetail event;

  /// Katılımcı avatarlı ayrı kutu çizilecekse false.
  final bool showCapacity;
  final VoidCallback? onPlace;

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
    final facts = [
      if (multiDay)
        _Fact(AppIcons.calendar, l.pdDate, EventFormat.detailWhen(context, e.startsAt, end), lessons)
      else
        _Fact(AppIcons.calendar, l.pdDate, EventFormat.dayMonth(context, e.startsAt), Fmt.pattern('EEEE', loc).format(e.startsAt)),
      // Tek günlükte gün tarihin altında yazıyor: yalnız saat.
      if (multiDay && days.isNotEmpty)
        _Fact(AppIcons.clock, l.pdDays, days, dayTime.isEmpty ? null : dayTime)
      else if (time.isNotEmpty)
        _Fact(AppIcons.clock, l.pdTime, time, null),
      _Fact(EventIcons.age, l.pdAge, _age(l), e.ageNote),
      _Fact(EventIcons.ticket, l.pdPrice, e.price > 0 ? Fmt.currency(e.price) : l.eventFree, e.priceNote),
    ];
    return Container(
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Column(
              children: [
                for (var i = 0; i < facts.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: facts[i]),
                        const SizedBox(width: 12),
                        Expanded(child: i + 1 < facts.length ? facts[i + 1] : const SizedBox.shrink()),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (showCapacity && e.capacity > 0) ...[
            Divider(height: 1, thickness: 1, color: p.line),
            Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: _Capacity(event: e)),
          ],
          if (e.placeName.isNotEmpty) ...[
            Divider(height: 1, thickness: 1, color: p.line),
            _Place(name: e.placeName, note: e.placeNote, onTap: onPlace),
          ],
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 15, color: p.teal, strokeWidth: 2.4),
              const SizedBox(width: 6),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut))),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.25)),
          if (sub != null && sub!.isNotEmpty) Text(sub!, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
        ],
      ),
    );
  }
}

class _Capacity extends StatelessWidget {
  const _Capacity({required this.event});

  final EventDetail event;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final left = (event.capacity - event.attendeeCount).clamp(0, event.capacity);
    final (text, color) = left > 0 ? (l.pdSpotsLeft(left, event.capacity), p.grnT) : (l.svcApplyGroupFull, p.pinkT);
    return Semantics(
      container: true,
      label: '${l.eventCapacityLabel}: $text',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l.eventCapacityLabel, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink))),
              Text(text, style: AppTypography.body(13, weight: FontWeight.w900, color: color)),
            ],
          ),
          const SizedBox(height: 8),
          AppProgressBar(value: event.fillRatio, height: 8, color: event.isFull ? p.hotFill : p.primary),
        ],
      ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({required this.name, this.note, this.onTap});

  final String name;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
    if (onTap == null) return row;
    return Pressable(
      onTap: onTap,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadii.tile)),
      semanticLabel: l.eventOpenPlace(name),
      child: row,
    );
  }
}

/// Son başvuru şeridi ("Başvuru son gün: 28 Ocak").
class EventDeadlineStrip extends StatelessWidget {
  const EventDeadlineStrip({super.key, required this.deadline});

  final DateTime deadline;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          AppIcon(AppIcons.clock, size: 18, color: p.ink, strokeWidth: 2.4),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.eventApplyDeadline(EventFormat.dayMonth(context, deadline)),
              style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dönemlik programın grupları: yaş aralıkları farklıysa yaşa göre bölümlü; her kartta saat bloğu, günler, "Haftada 2
/// gün · 8 ders" ve kalan yer. [onPick] verildiyse gruba dokununca o grupla başvuru açılır.
class EventGroupsSection extends StatelessWidget {
  const EventGroupsSection({super.key, required this.groups, this.onPick});

  final List<ApplicationGroup> groups;
  final ValueChanged<ApplicationGroup>? onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.pdGroupsTitle, style: AppTypography.display(20, color: p.ink))),
        const SizedBox(height: 4),
        Text(
          onPick == null ? l.pdGroupsCount(groups.length) : (groups.length > 1 ? l.pdGroupsHint : l.pdGroupHintSingle),
          style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4),
        ),
        const SizedBox(height: 12),
        GroupsByAge(
          groups: groups,
          itemBuilder: (g) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _GroupCard(group: g, onTap: onPick == null ? null : () => onPick!(g)),
          ),
        ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, this.onTap});

  final ApplicationGroup group;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final g = group;
    final title = GroupFormat.heading(context, g);
    final sub = GroupFormat.rhythm(l, g);
    final first = g.lessonDates.firstOrNull;
    final br = BorderRadius.circular(18);
    final card = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      decoration: BoxDecoration(color: p.bg, borderRadius: br),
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
              ],
            ),
          ),
          const SizedBox(width: 10),
          SpotsBadge(left: g.left, waitlistOpen: g.waitlistOpen),
          if (onTap != null) ...[const SizedBox(width: 6), AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4)],
        ],
      ),
    );
    if (onTap == null) return card;
    final ages = GroupFormat.ages(l, g.minAge, g.maxAge);
    return Pressable(
      onTap: onTap,
      borderRadius: br,
      semanticLabel: l.pdGroupApply([ages, title, GroupFormat.time(g.start, g.end), sub].where((s) => s.isNotEmpty).join(', ')),
      child: ExcludeSemantics(child: card),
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

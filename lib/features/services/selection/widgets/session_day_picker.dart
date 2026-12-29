import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/session.dart';
import '../../../../l10n/l10n.dart';
import '../../session/view_model/session_view_model.dart';
import '../../session/widgets/session_cell_sheet.dart';
import '../../widgets/discount_lines.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../view_model/program_selection_view_model.dart';

/// Seansla satılan programın (kort kiralama, günlük giriş) program sayfasındaki gün ve saat seçimi: üstte iki haftalık
/// takvim (boş saati olan gün yeşil, dolu gün kırmızı noktalı), altında seçilen günün saatleri tek seçimli liste olarak.
/// Dolu saat üstü çizili "Dolu" görünür, seçilemez (yedek listesi açıksa "Yedek" ile listeye girilir); boş saati
/// olmayan günde en yakın boş güne geçiş düğmesi çıkar. Günler [SessionViewModel.saleRange] aralığıdır; uzun satış
/// ufkunda takvim başlığındaki oklarla önceki / sonraki günler açılır.
class SessionDayPicker extends StatelessWidget {
  const SessionDayPicker({super.key, required this.vm});

  final SessionViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final days = vm.rangeDays;
    if (days.isEmpty) return _Notice(title: l.gsNoDaysTitle, body: l.gsNoDaysBody, icon: AppIcons.calendar);
    final day = vm.focusDay;
    final load = vm.loadOn(day);
    final session = vm.sessionDayOn(day);
    // Geçmiş saat gösterilmez; kalanlar saat sırasıyla.
    final slots = [
      for (final s in vm.slotsOn(day))
        if (vm.kindOf(s, session) != CellKind.past) s,
    ]..sort((a, b) => a.start.compareTo(b.start));
    final actionable = slots.any((s) => _TimeRow.tappable(vm.kindOf(s, session), s));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Calendar(vm: vm, days: days),
        const SizedBox(height: 20),
        _DayHeading(day: day, load: load),
        const SizedBox(height: 12),
        if (load.free == 0) ...[
          _DayEmpty(vm: vm, load: load),
          if (actionable) const SizedBox(height: 16),
        ],
        if (load.free > 0 || actionable) _TimeList(vm: vm, day: session, slots: slots),
      ],
    );
  }
}

/// Gösterilen seansların süresi ya da ücreti birbirinden farklı mı: farklıysa ortak satır ("Her seans…") yazılmaz, fark
/// saat düğmesinde görünür. Programın eksen bazlı ücreti (`listPrice`) bütün seanslara uygulanır.
({bool length, bool price}) _slotsVary(SessionViewModel vm) {
  final week = vm.state.dataOrNull;
  final slots = week?.slots ?? const <SessionSlot>[];
  return (
    length: {for (final s in slots) s.end.difference(s.start)}.length > 1,
    price: week?.listPrice == null && {for (final s in slots) s.price}.length > 1,
  );
}

/// Başlığın altındaki tek satır: seans süresi ve ücreti ("Her seans 1 saat · ₺300"); seans yoksa ya da seansların süresi
/// veya ücreti farklıysa boş.
String sessionSaleSubtitle(BuildContext context, SessionViewModel vm) {
  final l = context.l10n;
  final first = vm.state.dataOrNull?.slots.firstOrNull;
  final vary = _slotsVary(vm);
  if (first == null || vary.length || vary.price) return '';
  final minutes = first.end.difference(first.start).inMinutes;
  if (minutes <= 0) return '';
  final length = minutes % 60 == 0 ? l.gsHours(minutes ~/ 60) : l.gsMinutes(minutes);
  return l.gsEachSession(length, SvcFmt.price(context, vm.state.dataOrNull?.listPrice ?? first.price));
}

// ---- Takvim ----

/// Gün kartı ve ekran okuyucu için günün durumu: "11 boş", Dolu, Geçti, Tatil, Kapalı.
String _dayStatus(BuildContext context, DayLoad load) {
  final l = context.l10n;
  return switch (load.kind) {
    DayLoadKind.open => l.gsFreeCount(load.free),
    DayLoadKind.full => l.gsDayFull,
    DayLoadKind.past => l.gsDayPast,
    DayLoadKind.holiday => l.gsDayHoliday,
    DayLoadKind.closed => l.gsDayClosed,
  };
}

/// Pazartesi'den başlayan haftalar; pencerenin dışındaki günler soluk ve seçilemez. Başlıkta pencerenin aralığı
/// ("28 Aralık – 10 Ocak") ve renk açıklaması; uzun satış ufkunda önceki / sonraki günler okları.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.vm, required this.days});

  final SessionViewModel vm;
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final first = days.first, last = days.last;
    final start = SessionViewModel.mondayOf(first);
    final weeks = (last.difference(start).inHours / 24 / 7).floor() + 1;
    final range = '${Fmt.pattern('d MMMM', locale).format(first)} – ${Fmt.pattern('d MMMM', locale).format(last)}';
    Widget dot(Color c) => Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
    Widget legend(Color c, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [dot(c), const SizedBox(width: 6), Text(text, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut))],
    );
    Widget arrow(String icon, String label, bool enabled, Future<void> Function() onTap) => AppIconButton(
      icon: icon,
      semanticLabel: label,
      size: 44,
      iconSize: 20,
      background: p.sf2,
      color: enabled ? p.ink : p.line,
      onPressed: enabled ? onTap : null,
    );
    final paged = vm.canGoPrev || vm.canGoNext;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: p.line, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(range, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
                  ),
                ),
              ),
              if (paged) ...[
                arrow(SvcIcons.chevronLeft, l.gsEarlierDays, vm.canGoPrev, vm.prevWeek),
                const SizedBox(width: 8),
                arrow(AppIcons.chevronRight, l.gsLaterDays, vm.canGoNext, vm.nextWeek),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4),
            child: Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [legend(p.success, l.gsLegendFree), legend(p.error, l.gsDayFull)],
            ),
          ),
          const SizedBox(height: 12),
          // Haftanın günleri (ekran okuyucu her günü tam adıyla okur, başlık satırı atlanır).
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: _Fit(
                        Text(
                          Fmt.pattern('E', locale).format(start.add(Duration(days: i))).replaceAll('.', ''),
                          maxLines: 1,
                          style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (var w = 0; w < weeks; w++)
            Padding(
              padding: EdgeInsets.only(top: w == 0 ? 0 : 4),
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _CalendarDay(
                          vm: vm,
                          day: DateTime(start.year, start.month, start.day + w * 7 + i),
                          inRange: !DateTime(start.year, start.month, start.day + w * 7 + i).isBefore(first) &&
                              !DateTime(start.year, start.month, start.day + w * 7 + i).isAfter(last),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({required this.vm, required this.day, required this.inRange});

  final SessionViewModel vm;
  final DateTime day;
  final bool inRange;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final height = 48 * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.6);
    final number = Text('${day.day}', maxLines: 1, style: AppTypography.display(17, height: 1.1, color: p.borderStrong));
    // Pencerenin dışı (geçmiş ya da satış ufkunun ötesi): yalnız sayı, soluk; seçilmez, okunmaz.
    if (!inRange) return ExcludeSemantics(child: SizedBox(height: height, child: Center(child: _Fit(number))));
    final load = vm.loadOn(day);
    final selected = day == vm.focusDay;
    final today = vm.isToday(day);
    final onTeal = p.isDark ? p.onTile : p.paper;
    final usable = load.kind == DayLoadKind.open || load.kind == DayLoadKind.full;
    final Color? mark = switch (load.kind) {
      DayLoadKind.open => p.success,
      DayLoadKind.full => p.error,
      _ => null,
    };
    final fg = selected ? onTeal : (usable ? p.ink : p.mut);
    final date = Fmt.pattern('EEEE d MMMM', Localizations.localeOf(context).toString()).format(day);
    return Pressable(
      onTap: () => vm.selectDay(day),
      haptic: PressHaptic.selection,
      borderRadius: BorderRadius.circular(14),
      overlayColor: selected ? onTeal : null,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: l.gsDaySemantics(today ? '${l.gsToday}, $date' : date, _dayStatus(context, load)),
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: AppDurations.chip,
          height: height,
          decoration: BoxDecoration(
            color: selected ? p.teal : null,
            borderRadius: BorderRadius.circular(14),
            // Bugün: turkuaz halka.
            border: today && !selected ? Border.all(color: p.teal, width: 2) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Fit(
                Text(
                  '${day.day}',
                  maxLines: 1,
                  style: AppTypography.display(17, height: 1.1, color: fg),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: mark == null ? null : (selected ? onTeal : mark),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tek satır metin: sığmazsa küçülür (dar kart, büyük yazı).
class _Fit extends StatelessWidget {
  const _Fit(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, child: child);
}

// ---- Gün başlığı ve boş gün ----

class _DayHeading extends StatelessWidget {
  const _DayHeading({required this.day, required this.load});

  final DateTime day;
  final DayLoad load;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final title = Fmt.pattern('EEEE, d MMMM', Localizations.localeOf(context).toString()).format(day);
    return Semantics(
      liveRegion: true,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(title, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
          if (load.free > 0) Text(l.gsFreeHours(load.free), style: AppTypography.body(13, weight: FontWeight.w900, color: p.successText)),
        ],
      ),
    );
  }
}

class _DayEmpty extends StatelessWidget {
  const _DayEmpty({required this.vm, required this.load});

  final SessionViewModel vm;
  final DayLoad load;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final next = vm.nearestFreeDay;
    final text = switch (load.kind) {
      DayLoadKind.full => l.gsEmptyFull,
      DayLoadKind.past => l.gsEmptyPast,
      DayLoadKind.holiday => l.gsEmptyHoliday,
      _ => l.gsEmptyClosed,
    };
    return _Notice(
      title: text,
      // Şeridin sonraki günleri de varsa "önümüzdeki günlerde yok" denmez, o günler açılır.
      body: next == null && !vm.canGoNext ? l.gsNoneAhead : null,
      icon: load.kind == DayLoadKind.full ? AppIcons.clock : AppIcons.calendar,
      action: next == null
          ? (vm.canGoNext
                ? AppButton.outline(label: l.gsLaterDays, trailingIcon: AppIcons.chevronRight, onPressed: vm.nextWeek)
                : null)
          : AppButton.outline(
              label: l.gsNearest(SvcFmt.dayMonth(context, next)),
              trailingIcon: AppIcons.chevronRight,
              onPressed: () => vm.selectDay(next),
            ),
    );
  }
}

/// Gri kutuda ikonlu kısa açıklama; altında isteğe bağlı düğme.
class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.icon, this.body, this.action});

  final String title;
  final String? body;
  final String icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: AppIcon(icon, size: 20, color: p.mut, strokeWidth: 2.4)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(liveRegion: true, child: Text(title, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink, height: 1.35))),
                    if (body case final b?) ...[
                      const SizedBox(height: 4),
                      Text(b, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (action case final a?) ...[const SizedBox(height: 14), a],
        ],
      ),
    );
  }
}

// ---- Saatler ----

/// Seansı ötekilerden ayıran kısa bilgiler (satırda ve ekran okuyucu metninde): cinsiyete özel seans, aynı saatte
/// birden çok seans varsa adı, ücretler farklıysa fiyat. Süre satırdaki saat aralığında görünür.
List<String> Function(SessionSlot) _detailsFor(BuildContext context, SessionViewModel vm, List<SessionSlot> slots) {
  final l = context.l10n;
  final vary = _slotsVary(vm);
  final starts = <DateTime, int>{};
  for (final s in slots) {
    starts[s.start] = (starts[s.start] ?? 0) + 1;
  }
  return (s) => [
    ?switch (s.gender) {
      Gender.male => l.gsMen,
      Gender.female => l.gsWomen,
      _ => (starts[s.start] ?? 0) > 1 && s.label.isNotEmpty ? s.label : null,
    },
    if (vary.price) SvcFmt.price(context, s.price),
  ];
}

/// Seçilen günün saatleri: tek seçimli satırlar. Uzun günde önce ilk [_shown] saat (seçili saat hep görünür), "Bütün
/// saatleri göster" ile hepsi; gün değişince yine kısa liste.
class _TimeList extends StatefulWidget {
  const _TimeList({required this.vm, required this.day, required this.slots});

  final SessionViewModel vm;
  final SessionDay day;
  final List<SessionSlot> slots;

  @override
  State<_TimeList> createState() => _TimeListState();
}

class _TimeListState extends State<_TimeList> {
  static const _shown = 5;
  bool _all = false;

  @override
  void didUpdateWidget(_TimeList old) {
    super.didUpdateWidget(old);
    if (old.day.date != widget.day.date) _all = false;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final slots = widget.slots;
    final details = _detailsFor(context, widget.vm, slots);
    final selected = slots.indexWhere((s) => s.id == widget.vm.selectedSlot?.id);
    // Bir-iki saat için düğme gösterilmez.
    final short = !_all && slots.length > _shown + 1;
    final visible = short ? [for (final (i, s) in slots.indexed) if (i < _shown || i == selected) s] : slots;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in visible.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          _TimeRow(vm: widget.vm, day: widget.day, slot: s, details: details(s)),
        ],
        if (short)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: AppButton.text(
              label: l.gsShowAllTimes(slots.length),
              trailingIcon: AppIcons.chevronDown,
              onPressed: () => setState(() => _all = true),
            ),
          ),
      ],
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.vm, required this.day, required this.slot, required this.details});

  final SessionViewModel vm;
  final SessionDay day;
  final SessionSlot slot;

  /// Saatin yanındaki ayırt edici bilgiler ("Bayan", "₺400"); gerek yoksa boş.
  final List<String> details;

  /// Dokunulabilir: boş / seçili saat seçilir; yedek listesi açık dolu saat listeye, uygun olmayan neden sayfasına gider.
  static bool tappable(CellKind kind, SessionSlot s) =>
      kind == CellKind.open || kind == CellKind.selected || kind == CellKind.ineligible || (kind == CellKind.full && s.waitlistOpen);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final kind = vm.kindOf(slot, day);
    final selected = kind == CellKind.selected;
    final waitlist = kind == CellKind.full && slot.waitlistOpen;
    final enabled = tappable(kind, slot);
    final (String? tag, Color tagColor, bool strike) = switch (kind) {
      CellKind.selected => (l.gsSelected, p.teal, false),
      CellKind.open => (null, p.ink, false),
      CellKind.full when waitlist => (l.gsSlotWaitlist, p.pinkT, false),
      CellKind.full => (l.gsSlotFull, p.errorText, true),
      CellKind.ineligible => (l.svcCellIneligible, p.mut, false),
      CellKind.cancelled => (l.gsSlotCancelled, p.mut, true),
      _ => (l.gsSlotClosed, p.mut, false),
    };
    final range = '${SvcFmt.time(context, slot.start)}–${SvcFmt.time(context, slot.end)}';
    final fg = enabled ? p.ink : p.mut;
    final state = switch (kind) {
      CellKind.open || CellKind.selected => l.gsSlotFree,
      _ => tag ?? '',
    };
    return Pressable(
      onTap: enabled ? () => handleCellTap(context, vm, slot: slot, day: day, kind: kind) : null,
      haptic: PressHaptic.selection,
      borderRadius: BorderRadius.circular(16),
      selected: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: l.gsSlotSemantics([range, ...details].join(', '), state),
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? p.tealS : (enabled ? p.sf : p.sf2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? p.teal : (enabled ? p.line : p.sf2), width: 2),
          ),
          child: Row(
            children: [
              _Radio(selected: selected, enabled: kind == CellKind.open || selected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      range,
                      style: AppTypography.number(16, color: fg).copyWith(
                        fontWeight: FontWeight.w900,
                        decoration: strike ? TextDecoration.lineThrough : null,
                        decorationColor: fg,
                        decorationThickness: 2,
                      ),
                    ),
                    if (details.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(details.join(' · '), style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                      ),
                  ],
                ),
              ),
              if (tag != null) ...[
                const SizedBox(width: 10),
                Text(tag, style: AppTypography.body(13, weight: FontWeight.w900, color: tagColor)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tek seçim düğmesi: boşta çerçeve, seçilince turkuaz dolgu ve içte beyaz nokta; seçilemeyen saatte soluk çerçeve.
class _Radio extends StatelessWidget {
  const _Radio({required this.selected, required this.enabled});

  final bool selected, enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final onTeal = p.isDark ? p.onTile : p.paper;
    return AnimatedContainer(
      duration: AppDurations.chip,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? p.teal : null,
        border: selected ? null : Border.all(color: enabled ? p.borderStrong : p.line, width: 2),
      ),
      alignment: Alignment.center,
      child: selected
          ? Container(width: 8, height: 8, decoration: BoxDecoration(color: onTeal, shape: BoxShape.circle))
          : null,
    );
  }
}

// ---- Alt çubuk ----

/// Alt çubuğun solunda seçilen gün ve saat ile ücret (indirim varsa eski fiyat üstü çizili); seçim yoksa "Saat
/// seçmedin". "Devam et" düğmesi yanında.
class SessionChoiceLabel extends StatelessWidget {
  const SessionChoiceLabel({super.key, required this.vm});

  final ProgramSelectionViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final slot = vm.slot;
    final choice = slot == null
        ? l.gsNoTime
        : '${SvcFmt.dayMonth(context, slot.start)} · ${SvcFmt.time(context, slot.start)}';
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56, maxWidth: 150),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              choice,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(13, weight: FontWeight.w800, color: slot == null ? p.mut : p.ink, height: 1.25),
            ),
          ),
          const SizedBox(height: 2),
          DiscountedPrice(price: vm.fee, discount: vm.discount, fontSize: 18, compact: true),
        ],
      ),
    );
  }
}

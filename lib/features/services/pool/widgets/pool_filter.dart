import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../sports_school/widgets/sports_filter.dart';
import '../../widgets/svc_format.dart';
import '../view_model/pool_filters.dart';
import '../view_model/pools_view_model.dart';
import 'pool_service_row.dart';

/// Havuz süzgeci (sitedeki havuz sayfası gibi, üstüne yaş): tek satırda Dönem kutusu ve yanında "Filtrele" düğmesi
/// (üstünde sonuç sayısı). Düğme alt sayfada Tür, Yaş, Cinsiyet, Kontenjan, Gün, Saat ve Sırala'yı açar. Dönem kutusu
/// dönem bilgisi varsa çizilir.
class PoolFilterBar extends StatelessWidget {
  const PoolFilterBar({super.key, required this.vm});

  final PoolsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final term = vm.term;
    final button = _FilterButton(count: vm.activeFilterCount, results: vm.resultCount, onTap: () => showPoolFilters(context, vm));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        children: [
          if (vm.termKey == null)
            const Spacer()
          else ...[
            Expanded(
              child: SportsPickerField(
                field: l.svcSportsTermField,
                caption: term?.start != null && term?.end != null ? SvcFmt.weekRange(context, term!.start!, term.end!) : l.svcSportsTermField,
                value: term?.label ?? (vm.termKey == PoolsViewModel.openTerms ? l.havuzTermOpen : l.havuzTermAll),
                onTap: () async {
                  final key = await _pickTerm(context, vm);
                  if (key != null) vm.selectTerm(key);
                },
              ),
            ),
            const SizedBox(width: 8),
          ],
          button,
        ],
      ),
    );
  }
}

/// Dönem kutusuyla aynı boyda düğme: üstte sonuç sayısı ("8 program"), altta "Filtrele" ve seçim sayısı rozeti.
/// Seçim varken koyu dolgulu. Alt sayfayı açar (seçilebilir çip değil).
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.results, required this.onTap});

  final int count, results;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final on = count > 0;
    final (fg, sub) = on ? (p.bg, p.bg) : (p.ink, p.mut);
    final br = BorderRadius.circular(AppRadii.md);
    final caption = l.havuzResultCount(results);
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.light,
      scale: PressScale.small,
      borderRadius: br,
      overlayColor: on ? p.bg : null,
      semanticLabel: '${on ? l.havuzFilterCount('$count') : l.havuzFilter}, $caption',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: BoxConstraints(minHeight: easy ? 64 : 56),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: BoxDecoration(
            color: on ? p.ink : p.sf,
            borderRadius: br,
            border: Border.all(color: on ? p.ink : p.line, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(caption, maxLines: 1, style: AppTypography.body(easy ? 13 : 11, weight: FontWeight.w800, color: sub)),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(AppIcons.filter, size: easy ? 17 : 15, color: fg, strokeWidth: 2.4),
                  const SizedBox(width: 6),
                  Text(l.havuzFilter, style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: fg)),
                  if (on) ...[
                    const SizedBox(width: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(10)),
                      child: Text('$count', style: AppTypography.body(12, weight: FontWeight.w900, color: p.ink, height: 1)),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sitedeki "Filtrele" paneli: Tür, Yaş (sitede yok, uygulamada kaldı), Cinsiyet, Kontenjan, Gün, Saat, Sırala. Seçim
/// hemen uygulanır (liste arkada süzülür); "Göster (N)" sayfayı kapatır, "Temizle" bu sayfadaki seçimleri düşürür.
Future<void> showPoolFilters(BuildContext context, PoolsViewModel vm) => AppSheet.show<void>(
      context,
      builder: (ctx) => ListenableBuilder(listenable: vm, builder: (ctx, _) => _FilterSheet(vm: vm)),
    );

class _FilterSheet extends StatelessWidget {
  const _FilterSheet({required this.vm});

  final PoolsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    Widget pill(String label, bool on, VoidCallback onTap) => FilterPill(
          label: label,
          selected: on,
          onTap: onTap,
          height: easy ? 44 : 40,
          fontSize: easy ? 15 : 14,
        );
    final types = vm.typeOptions, ranges = vm.ageRanges, age = vm.age;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.havuzFilter, style: AppTypography.display(24, color: p.ink))),
        if (types.length > 1 || vm.type != null)
          _Section(title: l.havuzType, children: [
            pill(l.havuzTypeAll, vm.type == null, () => vm.selectType(null)),
            for (final t in types)
              pill('${t.key == PoolFilters.otherType ? l.havuzTypeOther : t.key} (${t.count})', vm.type == t.key, () => vm.selectType(t.key)),
          ]),
        if (ranges.length > 1 || age != null)
          _Section(title: l.svcSportsAgeField, children: [
            pill(l.svcSportsAllAges, age == null, () => vm.selectAge(null)),
            for (final r in ranges) pill(PoolFmt.age(l, r.min, r.max), r == age, () => vm.selectAge(r)),
          ]),
        _Section(title: l.havuzGender, children: [
          pill(l.havuzFilterAll, vm.gender == null, () => vm.selectGender(null)),
          for (final (g, label) in [
            (PoolGender.male, l.havuzGenderMale),
            (PoolGender.female, l.havuzGenderFemale),
            (PoolGender.mixed, l.havuzGenderMixed),
          ])
            pill(label, vm.gender == g, () => vm.selectGender(g)),
        ]),
        _Section(title: l.havuzCapacity, children: [
          pill(l.havuzFilterAll, vm.capacity == null, () => vm.selectCapacity(null)),
          pill(l.havuzCapacityAvailable, vm.capacity == PoolCapacity.available, () => vm.selectCapacity(PoolCapacity.available)),
          pill(l.havuzCapacityFull, vm.capacity == PoolCapacity.full, () => vm.selectCapacity(PoolCapacity.full)),
        ]),
        // Gün ve saat çoklu seçim: ikisi de seçilebilir.
        _Section(title: l.havuzDay, children: [
          pill(l.havuzWeekdays, vm.weekParts.contains(WeekPart.weekdays), () => vm.toggleWeekPart(WeekPart.weekdays)),
          pill(l.havuzWeekend, vm.weekParts.contains(WeekPart.weekend), () => vm.toggleWeekPart(WeekPart.weekend)),
        ]),
        _Section(title: l.havuzTime, children: [
          for (final (t, label, range) in [
            (DayTime.morning, l.havuzMorning, l.havuzMorningRange),
            (DayTime.noon, l.havuzNoon, l.havuzNoonRange),
            (DayTime.evening, l.havuzEvening, l.havuzEveningRange),
          ])
            pill('$label · $range', vm.dayTimes.contains(t), () => vm.toggleDayTime(t)),
        ]),
        _Section(title: l.havuzSort, children: [
          pill(l.havuzSortDefault, vm.sort == null, () => vm.selectSort(null)),
          pill(l.havuzSortPriceAsc, vm.sort == PoolSort.priceAsc, () => vm.selectSort(PoolSort.priceAsc)),
          pill(l.havuzSortPriceDesc, vm.sort == PoolSort.priceDesc, () => vm.selectSort(PoolSort.priceDesc)),
        ]),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: AppButton.outline(
                label: l.havuzFilterClear,
                size: AppButtonSize.large,
                onPressed: vm.activeFilterCount > 0 ? vm.clearFilters : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: AppButton(label: l.havuzFilterShow('${vm.resultCount}'), onPressed: () => Navigator.of(context).pop()),
            ),
          ],
        ),
      ],
    );
  }
}

/// Alt sayfada başlıklı çip grubu (sarılır, yatay kaydırma yok).
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: title,
        child: Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Text(title, style: AppTypography.body(context.easyMode ? 17 : 15, weight: FontWeight.w900, color: context.palette.ink)),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: children),
            ],
          ),
        ),
      );
}

/// Dönem listesi: "Kaydı açık olanlar", dönemler (kısa ad, ders tarihleri, kayıt durumu: "4 hizmette kayıt açık",
/// "Kayıt 23 Ara açılıyor") ve "Tüm dönemler". Seçilen anahtar döner.
Future<String?> _pickTerm(BuildContext context, PoolsViewModel vm) {
  final terms = vm.terms, selected = vm.termKey, open = vm.openCount;
  return AppSheet.show<String>(
    context,
    builder: (ctx) {
      final l = ctx.l10n;
      Widget row(String key, String label, String sub) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _TermRow(label: label, sub: sub, selected: key == selected, onTap: () => Navigator.of(ctx).pop(key)),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.svcSportsTermPick, style: AppTypography.display(24, color: ctx.palette.ink))),
          const SizedBox(height: 12),
          if (open > 0) row(PoolsViewModel.openTerms, l.havuzTermOpen, l.havuzOpenCount('$open')),
          for (final t in terms) row(t.key, t.label, _termSub(ctx, t)),
          row(PoolsViewModel.allTerms, l.havuzTermAll, ''),
        ],
      );
    },
  );
}

/// "26 Oca – 21 Şub · 4 hizmette kayıt açık" / "… · Kayıt 23 Ara açılıyor".
String _termSub(BuildContext context, PoolTerm term) {
  final l = context.l10n;
  final (start, end, opens) = (term.start, term.end, term.opensAt);
  final status = term.openCount > 0
      ? l.havuzOpenCount('${term.openCount}')
      : opens != null
      ? l.kytBadgeOpens(Fmt.pattern('d MMM', Localizations.localeOf(context).toString()).format(opens).replaceAll('.', ''))
      : '';
  return [if (start != null && end != null) SvcFmt.weekRange(context, start, end), status].where((s) => s.isNotEmpty).join(' · ');
}

class _TermRow extends StatelessWidget {
  const _TermRow({required this.label, required this.sub, required this.selected, required this.onTap});

  final String label, sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final br = BorderRadius.circular(AppRadii.md);
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      selected: selected,
      borderRadius: br,
      semanticLabel: [label, sub].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 14, 10),
          decoration: BoxDecoration(
            color: p.bg,
            borderRadius: br,
            border: Border.all(color: selected ? p.ink : p.line, width: selected ? 2.5 : 1.5),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                    if (sub.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(sub, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
                    ],
                  ],
                ),
              ),
              if (selected) ...[const SizedBox(width: 10), AppIcon(AppIcons.check, size: 20, color: p.teal, strokeWidth: 2.8)],
            ],
          ),
        ),
      ),
    );
  }
}

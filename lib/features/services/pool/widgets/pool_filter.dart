import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../l10n/l10n.dart';
import '../../sports_school/widgets/sports_filter.dart';
import '../../widgets/svc_format.dart';
import '../view_model/pools_view_model.dart';
import 'pool_service_row.dart';

/// Havuz süzgeci: Spor Okulları'ndaki gibi iki seçim kutusu (Dönem, Yaş); dokununca alt sayfa açılır.
/// Dönem kutusu dönem bilgisi varsa, yaş kutusu dönemde en az iki farklı yaş sınırı varsa çizilir.
class PoolFilterBar extends StatelessWidget {
  const PoolFilterBar({super.key, required this.vm});

  final PoolsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final term = vm.term;
    final ranges = vm.ageRanges;
    final termField = term == null
        ? null
        : SportsPickerField(
            field: l.svcSportsTermField,
            caption: term.start != null && term.end != null ? SvcFmt.weekRange(context, term.start!, term.end!) : l.svcSportsTermField,
            value: term.label,
            onTap: () async {
              final key = await _pickTerm(context, vm);
              if (key != null) vm.selectTerm(key);
            },
          );
    final age = vm.age;
    final ageField = ranges.length < 2
        ? null
        : SportsPickerField(
            field: l.svcSportsAgeField,
            caption: l.svcSportsAgeField,
            value: age == null ? l.svcSportsAllAges : PoolFmt.age(l, age.min, age.max),
            onTap: () async {
              final groups = [for (final r in ranges) AgeGroup(id: _id(r), label: PoolFmt.age(l, r.min, r.max))];
              final id = await pickSportAge(context, groups, age == null ? null : _id(age));
              if (id == null) return;
              vm.selectAge(id.isEmpty ? null : ranges.firstWhere((r) => _id(r) == id));
            },
          );
    final fields = [?termField, ?ageField];
    if (fields.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: context.easyMode || fields.length == 1
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < fields.length; i++) ...[if (i > 0) const SizedBox(height: 8), fields[i]],
              ],
            )
          : Row(
              children: [
                Expanded(flex: 3, child: termField!),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: ageField!),
              ],
            ),
    );
  }

  static String _id(AgeRange r) => '${r.min ?? ''}:${r.max ?? ''}';
}

/// Dönem listesi: kısa ad, ders tarihleri ve kayıt durumu ("4 hizmette kayıt açık", "Kayıt 23 Ara açılıyor").
Future<String?> _pickTerm(BuildContext context, PoolsViewModel vm) {
  final terms = vm.terms, selected = vm.term?.key;
  return AppSheet.show<String>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(ctx.l10n.svcSportsTermPick, style: AppTypography.display(24, color: ctx.palette.ink))),
        const SizedBox(height: 12),
        for (final t in terms)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _TermRow(term: t, selected: t.key == selected, onTap: () => Navigator.of(ctx).pop(t.key)),
          ),
      ],
    ),
  );
}

class _TermRow extends StatelessWidget {
  const _TermRow({required this.term, required this.selected, required this.onTap});

  final PoolTerm term;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(AppRadii.md);
    final (start, end, opens) = (term.start, term.end, term.opensAt);
    final status = term.openCount > 0
        ? l.havuzOpenCount('${term.openCount}')
        : opens != null
        ? l.kytBadgeOpens(Fmt.pattern('d MMM', Localizations.localeOf(context).toString()).format(opens).replaceAll('.', ''))
        : '';
    final sub = [if (start != null && end != null) SvcFmt.weekRange(context, start, end), status].where((s) => s.isNotEmpty).join(' · ');
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      selected: selected,
      borderRadius: br,
      semanticLabel: [term.label, sub].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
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
                    Text(term.label, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.25)),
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

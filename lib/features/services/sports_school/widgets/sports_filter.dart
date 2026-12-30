import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/group_format.dart';
import '../../widgets/svc_format.dart';
import '../view_model/sports_school_view_model.dart';

/// Dönemin görünen adı; dönemsiz programların satırında ([noTermId]) çeviriden.
String sportTermLabel(AppLocalizations l, SportTerm term) => term.id == noTermId ? l.svcSportsNoTerm : term.label;

/// Spor Okulları süzgeci: liste kaydırılırken yerinde duran iki seçim kutusu (Dönem, Yaş). Dokununca alt sayfada
/// liste açılır; uzun dönem adları ve çok sayıda yaş grubu yatay kaydırma gerektirmez. Kolay Mod'da alt alta.
class SportsFilterBar extends StatelessWidget {
  const SportsFilterBar({super.key, required this.vm, this.showTerm = true, this.ages});

  final SportsSchoolViewModel vm;
  final bool showTerm;

  /// Yaş seçicide gösterilecek gruplar; null → yaş kutusu yok.
  final List<AgeGroup>? ages;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final easy = context.easyMode;
    final term = vm.term;
    final termField = !showTerm || term == null
        ? null
        : SportsPickerField(
            field: l.svcSportsTermField,
            caption: term.group.isEmpty ? l.svcSportsTermField : _withoutYears(term.group),
            value: sportTermLabel(l, term),
            onTap: () async {
              final id = await pickSportTerm(context, vm);
              if (id != null) vm.selectTerm(id);
            },
          );
    final ageList = ages;
    final ageField = ageList == null
        ? null
        : SportsPickerField(
            field: l.svcSportsAgeField,
            caption: l.svcSportsAgeField,
            value: switch (vm.ageGroup) {
              final g? => GroupFormat.ageGroup(l, g),
              _ => l.svcSportsAllAges,
            },
            onTap: () async {
              final id = await pickSportAge(context, ageList, vm.ageGroupId);
              if (id != null) vm.selectAgeGroup(id.isEmpty ? null : id);
            },
          );
    final fields = [?termField, ?ageField];
    if (fields.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: easy || fields.length == 1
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

  /// Kutuda yer kazanmak için baştaki sezon yılları atılır ("2026-2027 Kış Spor Okulları" → "Kış Spor Okulları").
  static String _withoutYears(String s) {
    final rest = s.replaceFirst(RegExp(r'^\d{4}\s*[-–/]\s*\d{4}\s*'), '').trim();
    return rest.isEmpty ? s : rest;
  }
}

/// Seçim kutusu: küçük başlık + seçili değer + aşağı ok.
class SportsPickerField extends StatelessWidget {
  const SportsPickerField({super.key, required this.field, required this.caption, required this.value, required this.onTap});

  /// Erişilebilirlikte okunan alan adı ("Dönem").
  final String field;
  final String caption, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final easy = context.easyMode;
    final br = BorderRadius.circular(AppRadii.md);
    return Pressable(
      onTap: onTap,
      scale: PressScale.small,
      haptic: PressHaptic.light,
      borderRadius: br,
      semanticLabel: context.l10n.svcSportsPickerSemantics(field, caption == field ? value : '$caption $value'),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(color: p.sf, borderRadius: br, border: Border.all(color: p.line, width: 1.5)),
          child: Container(
            constraints: BoxConstraints(minHeight: easy ? 64 : 56),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(easy ? 13 : 11, weight: FontWeight.w800, color: p.mut),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: p.ink),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                AppIcon(AppIcons.chevronDown, size: 16, color: p.ink, strokeWidth: 2.6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dönem listesi: üst dönem başlıkları altında kısa ad, tarih aralığı ve kaç branşta grup olduğu. Seçilen kimlik döner.
Future<String?> pickSportTerm(BuildContext context, SportsSchoolViewModel vm) {
  final groups = vm.termGroups, selected = vm.termId;
  return AppSheet.show<String>(
    context,
    builder: (ctx) {
      final p = ctx.palette;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(ctx.l10n.svcSportsTermPick, style: AppTypography.display(24, color: p.ink))),
          for (final g in groups) ...[
            if (g.name.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Semantics(
                  header: true,
                  child: Text(g.name, style: AppTypography.body(13, weight: FontWeight.w900, color: p.mut)),
                ),
              )
            else
              const SizedBox(height: 12),
            for (final t in g.terms)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TermRow(
                  term: t,
                  branches: vm.branchCountOf(t.id),
                  selected: t.id == selected,
                  onTap: () => Navigator.of(ctx).pop(t.id),
                ),
              ),
          ],
        ],
      );
    },
  );
}

class _TermRow extends StatelessWidget {
  const _TermRow({required this.term, required this.branches, required this.selected, required this.onTap});

  final SportTerm term;
  final int branches;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(AppRadii.md);
    final (start, end) = (term.start, term.end);
    final sub = [
      if (start != null && end != null) SvcFmt.weekRange(context, start, end),
      if (branches > 0) l.svcSportsBranchCount('$branches'),
    ].join(' · ');
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      selected: selected,
      borderRadius: br,
      semanticLabel: [sportTermLabel(l, term), sub].where((s) => s.isNotEmpty).join(', '),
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
                    Text(sportTermLabel(l, term), style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.25)),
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

/// Yaş grupları sarılı çiplerle (yatay kaydırma yok); ilk çip "Tüm yaşlar". Dönüş: grup kimliği, tüm yaşlar için ''.
Future<String?> pickSportAge(BuildContext context, List<AgeGroup> ages, String? selected) => AppSheet.show<String>(
      context,
      builder: (ctx) {
        final l = ctx.l10n;
        final easy = ctx.easyMode;
        Widget pill(String label, String id, bool on) => FilterPill(
              label: label,
              selected: on,
              onTap: () => Navigator.of(ctx).pop(id),
              height: easy ? 44 : 40,
              fontSize: easy ? 15 : 14,
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l.svcSportsAgePick, style: AppTypography.display(24, color: ctx.palette.ink))),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                pill(l.svcSportsAllAges, '', selected == null),
                for (final a in ages) pill(GroupFormat.ageGroup(l, a), a.id, a.id == selected),
              ],
            ),
          ],
        );
      },
    );

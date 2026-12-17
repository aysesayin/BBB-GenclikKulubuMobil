import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/services/program_application.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/group_format.dart';
import '../view_model/apply_people_view_model.dart';
import 'event_facts.dart';
import 'event_format.dart';
import 'events_icons.dart';
import 'program_detail_parts.dart';

/// "Kimin için?" penceresinin sonucu: seçilen kişi ve seansı ya da "Çocuğunu ekle".
sealed class WhoChoice {
  const WhoChoice();
}

class WhoPerson extends WhoChoice {
  const WhoPerson(this.person, this.fit, this.group);

  final ApplyPerson person;
  final PersonFit fit;

  /// Kişiye uyan seans: tek seans uyuyorsa o, birkaçı uyuyorsa pencerede seçilen; seanssız programda null.
  final ApplicationGroup? group;
}

class WhoAddChild extends WhoChoice {
  const WhoAddChild();
}

/// Yaş aralığının kısa yazımı: "7–15", "7+", "15 ve altı".
String ageSpan(AppLocalizations l, int? min, int? max) => switch ((min, max)) {
  (final a?, final b?) => '$a–$b',
  (final a?, null) => '$a+',
  (null, final b?) => '0–$b',
  _ => '',
};

/// Seansın kısa adı (düğme ve rozet için): yaş aralığı, yoksa başlama saati, o da yoksa adı.
String groupShort(AppLocalizations l, ApplicationGroup g) {
  final ages = GroupFormat.ages(l, g.minAge, g.maxAge);
  if (ages.isNotEmpty) return ages;
  return g.start.isNotEmpty ? g.start.substring(0, g.start.length < 5 ? g.start.length : 5) : g.name;
}

/// Uyum rozeti: "Uygun · 7–9 yaş seansı" (uyan seansların yaşı tekse), "Uygun", "Katılamaz · yaş sınırı 7–15".
String? fitBadge(AppLocalizations l, PersonFit fit) {
  final labels = fit.groups.map((g) => groupShort(l, g)).toSet();
  return switch (fit.fit) {
    AgeFit.fits => labels.length == 1 ? l.pbFitsGroup(labels.single) : l.pbFits,
    AgeFit.tooYoung when fit.min != null => l.pbNotEligibleYet(fit.min!),
    AgeFit.tooYoung || AgeFit.tooOld => l.pbNotEligibleRange(ageSpan(l, fit.min, fit.max)),
    AgeFit.unknown => null,
  };
}

/// U3 / U7 / U9 · Kimin için başvuruyorsun? Önce kişi: uyan kişi seçilir; uymayan kırmızı ve nedeniyle, seçilemez.
/// Sonra seans: kişiye tek seans uyuyorsa o kendiliğinden seçilir, birkaçı uyuyorsa yalnız onlar listelenir. "Çocuğunu
/// ekle" her zaman var: çocuk ekli değilse büyük kartla (U7). [addedId]: az önce eklenen çocuk (U9, yeşil uyarı).
Future<WhoChoice?> showApplyWhoSheet(
  BuildContext context, {
  required EventDetail event,
  required List<ApplyPerson> people,
  String? addedId,
}) => AppSheet.show<WhoChoice>(
  context,
  builder: (_) => _WhoBody(event: event, people: people, addedId: addedId),
);

class _WhoBody extends StatefulWidget {
  const _WhoBody({required this.event, required this.people, this.addedId});

  final EventDetail event;
  final List<ApplyPerson> people;
  final String? addedId;

  @override
  State<_WhoBody> createState() => _WhoBodyState();
}

class _WhoBodyState extends State<_WhoBody> {
  late final Map<String, PersonFit> _fits = {for (final p in widget.people) p.id: ProgramAgeRule.of(widget.event, p)};
  String? _selected;

  /// Kişi başına seçilen seans (kişi değişince seçim onunla kalır).
  final Map<String, String> _groupOf = {};

  /// Seçili kişinin seçebileceği seanslar: yalnız birden çok seans uyuyorsa (tek seans kendiliğinden seçilir).
  List<ApplicationGroup> _choices(String id) {
    final groups = _fits[id]!.groups;
    return groups.length > 1 ? groups : const [];
  }

  ApplicationGroup? _groupFor(String id) {
    final fit = _fits[id]!;
    if (fit.group != null) return fit.group;
    final picked = _groupOf[id];
    return fit.groups.where((g) => g.id == picked).firstOrNull;
  }

  void _pick(String id) {
    _selected = id;
    // Birden çok seans uyuyor ama yalnız biri seçilebiliyorsa (diğerleri dolu) o seçili gelir.
    final open = _choices(id).where(EventGroupsSection.selectable).toList();
    if (!_groupOf.containsKey(id) && open.length == 1) _groupOf[id] = open.single.id;
  }

  @override
  void initState() {
    super.initState();
    // Seçili gelen: az önce eklenen (uyuyorsa), yoksa uyan ilk çocuk, o da yoksa uyan kişi (kendisi).
    final ok = widget.people.where((p) => _fits[p.id]!.ok).toList();
    final added = ok.where((p) => p.id == widget.addedId).firstOrNull;
    final first = (added ?? ok.where((p) => p.child).firstOrNull ?? ok.firstOrNull)?.id;
    if (first != null) _pick(first);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final e = widget.event;
    final kids = widget.people.where((x) => x.child).toList();
    final self = widget.people.where((x) => !x.child).firstOrNull;
    final added = widget.people.where((x) => x.id == widget.addedId).firstOrNull;
    final selected = widget.people.where((x) => x.id == _selected).firstOrNull;
    final range = ageSpan(l, e.ageMin, e.ageMax);
    final rangeText = _rangeText(l, e);
    final title = EventFormat.shortTitle(e.title, e.placeName);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (added != null) ...[
          ProgramAlert(
            tone: _fits[added.id]!.ok ? ProgramAlertTone.success : ProgramAlertTone.danger,
            title: l.profileChildAdded(added.name),
            body: _addedBody(l, added),
          ),
          const SizedBox(height: 16),
        ],
        Semantics(
          header: true,
          child: Text(l.pbWhoTitle, style: AppTypography.display(22, color: p.ink)),
        ),
        const SizedBox(height: 4),
        Text(
          rangeText.isEmpty ? title : '$title · $rangeText',
          style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
        ),
        const SizedBox(height: 14),
        for (final person in [?self, ...kids]) ...[
          _PersonRow(
            person: person,
            fit: _fits[person.id]!,
            selected: person.id == _selected,
            onTap: _fits[person.id]!.ok ? () => setState(() => _pick(person.id)) : null,
          ),
          const SizedBox(height: 8),
        ],
        if (kids.isEmpty)
          _NoChildCard(range: range, onAdd: () => Navigator.of(context).pop(const WhoAddChild()))
        else
          AddChildRow(
            sub: added != null ? l.pbAddAnotherSub : l.pbAddChildSub,
            onTap: () => Navigator.of(context).pop(const WhoAddChild()),
          ),
        if (selected != null && _choices(selected.id).isNotEmpty) ...[
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(l.pdGroupStep, style: AppTypography.display(18, color: p.ink)),
          ),
          const SizedBox(height: 2),
          Text(
            l.pbFittingGroups(_choices(selected.id).length),
            style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final g in _choices(selected.id))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EventGroupCard(
                group: g,
                radio: true,
                selected: _groupOf[selected.id] == g.id,
                onTap: EventGroupsSection.selectable(g) ? () => setState(() => _groupOf[selected.id] = g.id) : null,
              ),
            ),
        ],
        if (selected?.child ?? false) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(AppIcons.info, size: 16, color: p.mut, strokeWidth: 2.4),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.pbParentConsentNote,
                  style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut, height: 1.4),
                ),
              ),
            ],
          ),
        ],
        if (selected != null) ...[
          const SizedBox(height: 16),
          AppButton(
            label: selected.child ? l.pbContinueFor(selected.name) : l.pbContinueSelf,
            // Birkaç seans uyuyorsa seans seçilmeden geçilmez.
            onPressed: _choices(selected.id).isNotEmpty && _groupFor(selected.id) == null
                ? null
                : () => Navigator.of(context).pop(WhoPerson(selected, _fits[selected.id]!, _groupFor(selected.id))),
          ),
        ],
      ],
    );
  }

  String _rangeText(AppLocalizations l, EventDetail e) => switch ((e.ageMin, e.ageMax)) {
    (final int a, final int b) => l.eventAgeRange(a, b),
    (final int a, null) => l.eventAgeMin(a),
    _ => GroupFormat.ages(l, e.ageMin, e.ageMax),
  };

  String _addedBody(AppLocalizations l, ApplyPerson c) {
    final fit = _fits[c.id]!;
    if (!fit.ok) return l.pbAddedNotFit(c.name, ageSpan(l, fit.min, fit.max));
    final age = c.age;
    if (age == null) return l.pbAddedFitsNoAge(c.name);
    final labels = fit.groups.map((g) => groupShort(l, g)).toSet();
    return labels.length == 1 ? l.pbAddedFitsGroup(c.name, age, labels.single) : l.pbAddedFits(c.name, age);
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.fit, required this.selected, this.onTap});

  final ApplyPerson person;
  final PersonFit fit;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final blocked = !fit.ok;
    final name = person.child ? person.name : l.pbYou;
    final title = person.age == null ? name : l.pbPersonAge(name, person.age!);
    final badge = fitBadge(l, fit);
    final (bg, border) = blocked
        ? (p.errorSoft, p.errorText.withValues(alpha: .45))
        : selected
        ? (p.tealS, p.teal)
        : (p.sf, p.line);
    final br = BorderRadius.circular(16);
    final row = AnimatedContainer(
      duration: AppDurations.chip,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: br,
        border: Border.all(color: border, width: 2),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: blocked ? p.sf : p.tealS, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(
              (person.child ? person.name : name).characters.firstOrNull?.toUpperCase() ?? '?',
              style: AppTypography.display(18, color: blocked ? p.errorText : p.teal),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.25),
                ),
                if (badge != null) ...[const SizedBox(height: 6), _FitBadge(text: badge, ok: !blocked)],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (blocked)
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: p.errorText, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AppIcon(AppIcons.close, size: 14, color: p.sf, strokeWidth: 3),
            )
          else
            AnimatedContainer(
              duration: AppDurations.chip,
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? p.teal : p.sf,
                border: Border.all(color: selected ? p.teal : p.borderStrong, width: 2),
              ),
              alignment: Alignment.center,
              child: selected ? AppIcon(AppIcons.check, size: 14, color: p.sf, strokeWidth: 3.2) : null,
            ),
        ],
      ),
    );
    // Radyo durumu düğmenin kendi düğümünde (dıştan Semantics ile sarmak Pressable'da işe yaramaz) (WCAG 4.1.2).
    return Pressable(
      onTap: blocked ? null : onTap,
      borderRadius: br,
      haptic: PressHaptic.selection,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      semanticLabel: [title, ?badge].join(', '),
      child: ExcludeSemantics(child: row),
    );
  }
}

class _FitBadge extends StatelessWidget {
  const _FitBadge({required this.text, required this.ok, this.onSoft = false});

  final String text;
  final bool ok;

  /// Beyaz satırda (sayfadaki uyarı): kırmızı rozet de açık kırmızı zeminli.
  final bool onSoft;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = ok ? (p.successSoft, p.successText) : (p.errorSoft, p.errorText);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: ok || onSoft ? bg : p.sf, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(ok ? AppIcons.check : AppIcons.close, size: 12, color: fg, strokeWidth: 3),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: AppTypography.body(12, weight: FontWeight.w900, color: fg, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Çocuğunu ekle" satırı: "Kimin için?" listesinin ve sayfadaki uyarının altında.
class AddChildRow extends StatelessWidget {
  const AddChildRow({super.key, required this.sub, required this.onTap});

  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(16);
    return Pressable(
      onTap: onTap,
      borderRadius: br,
      semanticLabel: '${l.pbAddChild}, $sub',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: br,
          border: Border.all(color: p.teal.withValues(alpha: .6), width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AppIcon(AppIcons.plus, size: 20, color: p.sf, strokeWidth: 3),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.pbAddChild,
                    style: AppTypography.body(15, weight: FontWeight.w900, color: p.teal),
                  ),
                  Text(
                    sub,
                    style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
                  ),
                ],
              ),
            ),
            AppIcon(AppIcons.chevronRight, size: 18, color: p.teal, strokeWidth: 2.4),
          ],
        ),
      ),
    );
  }
}

/// U7 · Çocuk ekli değil: belirgin turkuaz kart ve "Çocuğunu ekle".
class _NoChildCard extends StatelessWidget {
  const _NoChildCard({required this.range, required this.onAdd});

  final String range;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.tealS,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.teal, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: AppIcon(EventIcons.age, size: 22, color: p.sf, strokeWidth: 2.4),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(l.pbAddChild, style: AppTypography.display(18, color: p.ink)),
                    ),
                    Text(
                      l.pbNoChildSub,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            range.isEmpty ? l.pbNoChildBodyAny : l.pbNoChildBody(range),
            style: AppTypography.body(14, weight: FontWeight.w700, color: p.ink, height: 1.4),
          ),
          const SizedBox(height: 14),
          AppButton(label: l.pbAddChild, icon: AppIcons.plus, onPressed: onAdd),
        ],
      ),
    );
  }
}

/// B · Sayfadaki "Kendi adına başvuramazsın" uyarısının içi: kişi ve çocukları birer satırda (uyan yeşil rozetle,
/// uymayan kırmızı), altında her zaman "Çocuğunu ekle".
class FamilyFitRows extends StatelessWidget {
  const FamilyFitRows({super.key, required this.people, required this.onAddChild});

  final List<(ApplyPerson, PersonFit)> people;
  final VoidCallback? onAddChild;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final kids = people.where((x) => x.$1.child).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (person, fit) in people) ...[
          _FamilyRow(person: person, fit: fit),
          const SizedBox(height: 8),
        ],
        if (onAddChild != null) AddChildRow(sub: kids == 0 ? l.pbNoChildSub : l.pbAddAnotherSub, onTap: onAddChild!),
      ],
    );
  }
}

class _FamilyRow extends StatelessWidget {
  const _FamilyRow({required this.person, required this.fit});

  final ApplyPerson person;
  final PersonFit fit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ok = fit.ok;
    final name = person.child ? person.name : l.pbYou;
    final title = person.age == null ? name : l.pbPersonAge(name, person.age!);
    final badge = fitBadge(l, fit);
    return Semantics(
      container: true,
      label: [title, ?badge].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: ok ? p.tealS : p.errorSoft, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(
                name.characters.firstOrNull?.toUpperCase() ?? '?',
                style: AppTypography.display(16, color: ok ? p.teal : p.errorText),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                  if (badge != null) ...[const SizedBox(height: 5), _FitBadge(text: badge, ok: ok, onSoft: true)],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

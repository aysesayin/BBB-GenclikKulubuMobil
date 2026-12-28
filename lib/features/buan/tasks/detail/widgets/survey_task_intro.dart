import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/utils/image_sizing.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../l10n/l10n.dart';
import '../../../widgets/buan_tabs_header.dart';
import '../../../widgets/buan_ui.dart';
import '../../../widgets/task_card.dart';
import 'task_detail_parts.dart';

/// Otomatik anket görevinin tanıtımı (anketlere gitmeden önceki sayfa): kapak kartı (çağrı metni + kazanılacak BUAN +
/// anket çizimi ya da kurum görseli), "Nasıl yapılır?" adımları, sıklık / sınır satırları ve kurallar. Görev adı sayfa
/// başlığında yazar, kartta tekrarlanmaz. Durum kutusu yalnız görev yapılamıyorken görünür.
class SurveyTaskIntro extends StatelessWidget {
  const SurveyTaskIntro({super.key, required this.task});

  final BuanTask task;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final available = task.status == BuanTaskStatus.available;
    final amount = _rewardText(l, task);
    final ownSteps = task.steps.isNotEmpty;
    final steps = ownSteps
        ? task.steps
        : [
            task.surveyTemplateId == null ? l.taskSurveyStepPick : l.taskSurveyStepOpen,
            l.taskSurveyStepAnswer,
            task.needsApproval ? l.taskSurveyStepEarnApproval(amount) : l.taskSurveyStepEarn(amount),
          ];
    final caps = buanTaskCaps(l, task);
    final facts = [
      if (task.frequency case final f? when f.isNotEmpty) (AppIcons.refresh, l.taskSurveyFrequency, buanFrequencyText(l, f)),
      if (caps != null) (AppIcons.clock, l.taskSurveyLimit, '${context.upper(caps.substring(0, 1))}${caps.substring(1)}'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hero(task: task, amount: amount),
        if (!available) ...[const SizedBox(height: 14), TaskStatusBox(task: task)],
        const SizedBox(height: 22),
        _Title(l.buanTaskDetailSteps),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (var i = 0; i < steps.length; i++) _Step(index: i + 1, text: steps[i], last: i == steps.length - 1)],
          ),
        ),
        // Adımlar panelden geldiyse onay bilgisi onlarda olmayabilir; ayrıca yazılır.
        if (ownSteps && available && task.needsApproval) ...[
          const SizedBox(height: 8),
          Text(l.buanTaskAutoApproval, style: AppTypography.body(13, color: context.palette.mut)),
        ],
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final (i, (icon, label, value)) in facts.indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: context.palette.line),
                  _Fact(icon: icon, label: label, value: value),
                ],
              ],
            ),
          ),
        ],
        if (task.rules.isNotEmpty) ...[
          const SizedBox(height: 22),
          _Title(l.buanEarnSheetRules),
          for (final r in task.rules) TaskRuleRow(text: r),
        ],
      ],
    );
  }

  /// "+25 BUAN"; aralıklı ödülde "+10–200 BUAN".
  static String _rewardText(AppLocalizations l, BuanTask t) {
    final max = t.pointsMax;
    final min = Fmt.number(t.points);
    return l.surveyRewardBadge(max != null && max > t.points ? '$min–${Fmt.number(max)}' : min);
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      header: true,
      child: Text(text, style: AppTypography.display(20, color: context.palette.ink)),
    ),
  );
}

/// Kapak kartı: karo renginde zemin; solda çağrı metni ve ödül çipi, sağda anket çizimi. Kurum görseli varsa çizim
/// yerine kartın üstünde o durur. Büyük yazıda çizim çekilir, metne yer kalır.
class _Hero extends StatelessWidget {
  const _Hero({required this.task, required this.amount});

  final BuanTask task;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final url = task.imageUrl;
    final showArt = url == null && MediaQuery.textScalerOf(context).scale(1) <= 1.5;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: ColoredBox(
        color: buanTile(p, task.tile),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (url != null)
              ExcludeSemantics(
                child: CachedNetworkImage(
                  imageUrl: url,
                  height: 160,
                  fit: BoxFit.cover,
                  memCacheWidth: imageCacheWidth(context, height: 160),
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            Stack(
              children: [
                if (showArt)
                  PositionedDirectional(
                    end: -50,
                    top: -40,
                    child: Container(
                      width: 230,
                      height: 230,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.paper.withValues(alpha: .28)),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UnbrokenText(
                              task.subtitle.isEmpty ? l.taskSurveyIntro : task.subtitle,
                              style: AppTypography.display(22, height: 1.15, color: p.onTile),
                            ),
                            const SizedBox(height: 16),
                            _RewardChip(task: task, amount: amount),
                          ],
                        ),
                      ),
                      if (showArt) ...[const SizedBox(width: 12), _SurveyArt(palette: p)],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RewardChip extends StatelessWidget {
  const _RewardChip({required this.task, required this.amount});

  final BuanTask task;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: buanTaskRewardLabel(context.l10n, task),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(22)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BuanCoin(size: 28),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(amount, maxLines: 1, softWrap: false, style: AppTypography.number(17, color: p.purT)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Anket kâğıdı: işaretli iki yanıt, boş üçüncü satır ve kalem.
class _SurveyArt extends StatelessWidget {
  const _SurveyArt({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final paper = p.paper.hex, ink = p.onTile.hex, accent = p.buanFill.hex, pen = p.yel.hex;
    String row(int y, int w, {required bool checked}) =>
        '<circle cx="31" cy="$y" r="8" fill="${checked ? accent : 'none'}" stroke="${checked ? accent : ink}" stroke-width="2.5"/>'
        '${checked ? '<path d="M27 $y l3 3 l5.5 -6" fill="none" stroke="$paper" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>' : ''}'
        '<rect x="46" y="${y - 3}" width="$w" height="6" rx="3" fill="$ink" opacity=".22"/>';
    return SvgArt(
      '<svg viewBox="4 0 116 124">'
      '<g transform="rotate(4 50 62)">'
      '<rect x="12" y="14" width="78" height="100" rx="13" fill="$paper"/>'
      '<rect x="34" y="6" width="34" height="16" rx="8" fill="$ink"/>'
      '${row(43, 32, checked: true)}${row(66, 26, checked: true)}${row(89, 30, checked: false)}'
      '</g>'
      '<g transform="rotate(38 88 88)">'
      '<rect x="81" y="54" width="14" height="46" rx="4" fill="$pen" stroke="$ink" stroke-width="2.5"/>'
      '<path d="M81 98 L88 113 L95 98 Z" fill="$paper" stroke="$ink" stroke-width="2.5" stroke-linejoin="round"/>'
      '</g></svg>',
      width: 108,
      height: 115,
    );
  }
}

/// Numaralı adım; adımlar ince bir çizgiyle birbirine bağlanır.
class _Step extends StatelessWidget {
  const _Step({required this.index, required this.text, required this.last});

  final int index;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: p.purS, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text('$index', style: AppTypography.number(14, color: p.purT))),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 4), color: p.line),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 5, bottom: last ? 5 : 20),
                child: Text(text, style: AppTypography.body(15, weight: FontWeight.w800, height: 1.35, color: p.ink)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Sıklık · Ayda 4" satırı: solda ikon ve ad, sağda değer; sığmazsa değer alta iner.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final String icon, label, value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            AppIcon(icon, size: 18, color: p.mut, strokeWidth: 2.4),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text(label, style: AppTypography.body(14, color: p.mut)),
                  Text(value, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

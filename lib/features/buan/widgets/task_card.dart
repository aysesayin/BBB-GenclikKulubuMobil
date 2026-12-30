import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../l10n/l10n.dart';
import 'buan_icons.dart';
import 'buan_tabs_header.dart';
import 'buan_ui.dart';

/// Kilit nedeni metni: sunucu metni > sıklık limiti ("74 gün sonra") > yaş sınırı.
String buanTaskLockLabel(AppLocalizations l, BuanTask t, {DateTime? now}) {
  if (t.lockLabel case final s? when s.isNotEmpty) return s;
  final at = t.availableAt;
  if (t.lock == BuanTaskLock.limit && at != null) {
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    final days = DateUtils.dateOnly(at.toLocal()).difference(today).inDays;
    if (days >= 0) return l.buanEarnAvailableIn(days);
  }
  if (t.lock == BuanTaskLock.age) {
    if (t.minAge != null) return l.buanEarnAgeMin(t.minAge!);
    if (t.maxAge != null) return l.buanEarnAgeMax(t.maxAge!);
  }
  return l.buanEarnStatusLocked;
}

/// Otomatik görevin nasıl kazanıldığı ("bir anketi yanıtlayınca kazanılır").
String buanTaskAutoHow(AppLocalizations l, BuanTask t) => switch (t.type) {
  BuanTaskType.survey => l.buanTaskAutoSurvey,
  BuanTaskType.qr => l.buanTaskAutoVisit,
  BuanTaskType.attend => l.buanTaskAutoAttend,
  BuanTaskType.invite => l.buanTaskAutoInvite,
  BuanTaskType.steps when t.stepGoal != null => l.buanTaskAutoSteps(Fmt.number(t.stepGoal!)),
  BuanTaskType.appLogin => l.buanTaskAutoAppLogin,
  BuanTaskType.watch => l.buanTaskAutoWatch,
  _ => l.buanTaskAutoOther,
};

/// Görevin ödülü, ekran okuyucu için: "25 BUAN" ya da aralıklı ödülde "10 ile 200 arası BUAN".
String buanTaskRewardLabel(AppLocalizations l, BuanTask t) {
  final max = t.pointsMax;
  if (max != null && max > t.points) return l.buanEarnRangeSemantics(Fmt.number(t.points), Fmt.number(max));
  return l.buanAmount(Fmt.number(t.points));
}

/// Tavanlar: "günde en çok 2, ayda en çok 10"; tavansız görevde null.
String? buanTaskCaps(AppLocalizations l, BuanTask t) {
  final caps = [
    if (t.dailyCap case final n?) l.buanTaskCapDaily(n),
    if (t.weeklyCap case final n?) l.buanTaskCapWeekly(n),
    if (t.monthlyCap case final n?) l.buanTaskCapMonthly(n),
  ];
  return caps.isEmpty ? null : caps.join(', ');
}

/// Kart / detay karosu: kurum görseli varsa o (yüklenemezse karo), yoksa renkli karo ve tür ikonu.
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, this.size = 52});

  final BuanTask task;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = size >= 64 ? 20.0 : 18.0;
    final tile = IconTile(icon: BuanIcons.of(task), color: buanTile(p, task.tile), size: size, radius: radius, iconSize: size / 2);
    final url = task.imageUrl;
    if (url == null) return tile;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: imageCacheWidth(context, width: size, height: size),
        placeholder: (_, _) => tile,
        errorWidget: (_, _, _) => tile,
      ),
    );
  }
}

/// Görev kartı: 52 px karo · başlık · alt metin; altında durum rozeti + puan rozeti satırı;
/// ilerleme çubuğu kendi satırında. 360 px'te hiçbir şey kırılmaz / kesilmez. Ekran okuyucu başlık, alt metin, ödül
/// ve durumu tek düğümde okur.
class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.task, required this.onTap});

  final BuanTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final (String label, String icon, Color bg, Color fg) = switch (task.status) {
      BuanTaskStatus.available when task.automatic => (l.buanTaskAutoLabel, AppIcons.sparkle, p.tealS, p.teal),
      BuanTaskStatus.available => (l.buanEarnStatusAvailable, BuanIcons.arrowRight, p.tealS, p.teal),
      BuanTaskStatus.pending => (l.buanEarnStatusPending, AppIcons.clock, p.yelS, p.warningText),
      BuanTaskStatus.done => (l.buanEarnStatusDone, AppIcons.check, p.grnS, p.grnT),
      BuanTaskStatus.locked => (buanTaskLockLabel(l, task), AppIcons.lock, p.sf2, p.mut),
    };
    final dim = task.isDone || task.isLocked;
    final showProgress = task.progress != null && !dim;
    final percent = ((task.progress ?? 0).clamp(0.0, 1.0) * 100).round();
    final how = buanTaskAutoHow(l, task);
    final title = buanTaskTitle(l, task.title);
    final subtitle = task.subtitle.isNotEmpty || !task.automatic ? buanFrequencyText(l, task.subtitle) : '${context.upper(how.substring(0, 1))}${how.substring(1)}';
    final semantics = l.taskCardSemantics(title, subtitle, buanTaskRewardLabel(l, task), label);
    // Tamamlanan / kilitli kart hâlâ açılır: metin soluklaştırılmaz (WCAG 1.4.3); durum rozetteki söz ve ikonla,
    // yalnız karo soluk.
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      // Ödül ve ilerleme de okunur (görsel rozet ve çubuk ExcludeSemantics içinde).
      semanticLabel: showProgress ? '$semantics. ${l.a11yBuanTaskProgress(percent)}' : semantics,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: easy ? 72 : 0),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Opacity(opacity: dim ? .6 : 1, child: TaskTile(task: task)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, height: 1.2, color: dim ? p.mut : p.ink),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            maxLines: easy ? 3 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body(easy ? 14 : 12, color: p.mut),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Flexible(
                              child: _StatusPill(label: label, icon: icon, bg: bg, fg: fg),
                            ),
                            const SizedBox(width: 8),
                            TaskPointsBadge(task: task),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // Dolgu zeminde ≥ 3:1; yüzde yazıyla da görünür (WCAG 1.4.11, 1.4.1).
              if (showProgress) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: AppProgressBar(value: task.progress!, color: p.teal)),
                    const SizedBox(width: 8),
                    Text(l.taskStepsPercent(percent), style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Durum rozeti: dar ekranda uzun kilit metni sığmazsa küçülür, asla satır kırmaz.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.icon, required this.bg, required this.fg});

  final String label, icon;
  final Color bg, fg;

  @override
  Widget build(BuildContext context) => Container(
    height: 24,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 12, color: fg, strokeWidth: 3),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: AppTypography.body(11, weight: FontWeight.w900, color: fg),
          ),
        ],
      ),
    ),
  );
}

/// Sabit genişlikli puan rozeti. Aralıklı ödülde ("+10–200") aynı görünümle metin rozeti.
class TaskPointsBadge extends StatelessWidget {
  const TaskPointsBadge({super.key, required this.task});

  final BuanTask task;

  static const _minWidth = 76.0, _height = 30.0;

  @override
  Widget build(BuildContext context) {
    final max = task.pointsMax;
    if (max == null || max <= task.points) {
      return BuanPointsBadge(points: task.points, minWidth: _minWidth, height: _height);
    }
    final p = context.palette;
    final l = context.l10n;
    final min = Fmt.number(task.points), top = Fmt.number(max);
    // TODO(varsayım): BuanPointsBadge yalnız tek değer alıyor; aralık için aynı ölçülerde yerel rozet.
    return Semantics(
      label: l.buanEarnRangeSemantics(min, top),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: _minWidth),
        height: _height,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: p.purS, borderRadius: BorderRadius.circular(_height / 2)),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(l.buanEarnRange(min, top), maxLines: 1, softWrap: false, style: AppTypography.number(13, color: p.purT)),
        ),
      ),
    );
  }
}

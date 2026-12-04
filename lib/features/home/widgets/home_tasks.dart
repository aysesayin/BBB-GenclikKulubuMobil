import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/app_link.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../home_links.dart';
import 'home_icons.dart';
import 'home_soon.dart';

/// "Bugünün Görevleri": 158 px kartlar, ilerleme halkası + sabit genişlikli puan rozeti.
///
/// [HomeTasks.comingSoon]: görev backend'i gelene dek (canlı) ilk tasarımdaki aynı üç kart — Bir Adım At · İzle Kazan
/// · Cevapla Kazan; halka boş, puan rozetinin yerinde aynı ölçüde "Yakında", alt satırda görevin kısa tanımı (sahte
/// ilerleme/puan yok). Dokununca "Çok yakında" sayfası açılır.
class HomeTasks extends StatelessWidget {
  const HomeTasks({super.key, required List<HomeTask> this.tasks});

  const HomeTasks.comingSoon({super.key}) : tasks = null;

  /// null → "Yakında" kartları.
  final List<HomeTask>? tasks;

  static List<HomeTask> _soonTasks(AppLocalizations l) => [
    HomeTask(id: 'soon.steps', title: l.taskStepsTitle, subtitle: l.homeSoonTaskSteps, icon: 'steps', accent: 'green', link: const AppLink(type: 'steps')),
    HomeTask(id: 'soon.watch', title: l.taskWatchTitle, subtitle: l.homeSoonTaskWatch, icon: 'play', accent: 'teal', link: const AppLink(type: 'watchEarn')),
    HomeTask(id: 'soon.quiz', title: l.taskQuizTitle, subtitle: l.homeSoonTaskQuiz, icon: 'question', accent: 'pink', link: const AppLink(type: 'quiz')),
  ];

  @override
  Widget build(BuildContext context) {
    final soon = tasks == null;
    final items = tasks ?? _soonTasks(context.l10n);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: context.l10n.homeTasksTitle, onAction: () => context.go(Routes.buan)),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    _TaskCard(task: items[i], soon: soon),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, this.soon = false});

  final HomeTask task;

  /// "Yakında" kartı: puan yerine "Yakında" rozeti, dokununca "Çok yakında" sayfası.
  final bool soon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = switch (task.accent) {
      'green' => p.grnT,
      'pink' => p.pinkT,
      'purple' => p.purT,
      'yellow' => p.accentText,
      _ => p.teal,
    };
    return SizedBox(
      width: 158,
      child: AppCard(
        padding: const EdgeInsets.all(14),
        semanticLabel: soon ? context.l10n.homeSoonItemSemantics(task.title) : null,
        onTap: soon ? () => context.push(Routes.comingSoon) : () => openLink(context, task.link),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ProgressRing(
                  value: task.progress,
                  color: accent,
                  child: AppIcon(HomeIcons.of(task.icon), size: 20, color: accent),
                ),
                const SizedBox(width: 6),
                Flexible(child: soon ? const HomeSoonPointsBadge() : BuanPointsBadge(points: task.points)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              task.title,
              style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink, height: 1.2),
            ),
            const SizedBox(height: 10),
            Text(task.subtitle, style: AppTypography.body(12, color: p.mut)),
          ],
        ),
      ),
    );
  }
}

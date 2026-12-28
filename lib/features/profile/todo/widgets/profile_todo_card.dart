import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_icons.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/profile_todo_view_model.dart';

/// Profil'de "Yapılacaklar" kartı; iş yoksa yer kaplamaz. Satır ilgili sayfayı açar, dönünce kart yenilenir.
class ProfileTodoCard extends StatelessWidget {
  const ProfileTodoCard({super.key, this.large = false});

  /// Kolay Mod: daha büyük yazı ve satır.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProfileTodoViewModel>();
    if (vm.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;

    Future<void> open(String route) async {
      await context.push(route);
      await vm.load();
    }

    final rows = [
      for (final s in vm.surveys)
        _Row(
          icon: AppIcons.poll,
          title: l.yapilacakSurvey(s.programName ?? l.yapilacakSurveyFallback),
          detail: s.deadline == null ? null : l.yapilacakSurveyDue(Fmt.dayMonth(s.deadline!.toLocal(), lang)),
          onTap: () => open(Routes.survey(s.id)),
          large: large,
        ),
      for (final d in vm.documents)
        _Row(
          icon: ProfileIcons.document,
          title: l.yapilacakDocument(d.document.fileName),
          detail: l.yapilacakDocumentLeft(d.daysLeft),
          onTap: () => open(Routes.documents),
          large: large,
        ),
      for (final d in vm.discounts)
        _Row(
          icon: ProfileIcons.percent,
          title: l.yapilacakDiscount(d.typeName),
          detail: l.yapilacakDiscountWait,
          onTap: () => open(Routes.discounts),
          large: large,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: ColoredBox(
            color: p.sf,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(header: true, child: Text(l.yapilacakTitle, style: AppTypography.display(large ? 20 : 18, color: p.ink))),
                      ),
                      const SizedBox(width: 8),
                      StatusPill(label: l.yapilacakCount(vm.count), icon: AppIcons.bell, background: p.yelS, foreground: p.warningText),
                    ],
                  ),
                ),
                for (final (i, r) in rows.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: p.line), r],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.detail, required this.onTap, required this.large});

  final String icon, title;
  final String? detail;
  final VoidCallback onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tile = large ? 44.0 : 36.0;
    return Pressable(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: large ? 72 : 62),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: tile,
              height: tile,
              decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(AppRadii.sm)),
              alignment: Alignment.center,
              child: AppIcon(icon, size: large ? 24 : 20, color: p.warningText, strokeWidth: 2.2),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UnbrokenText(title, style: AppTypography.body(large ? 17 : 15, weight: FontWeight.w800, color: p.ink)),
                  if (detail != null) UnbrokenText(detail!, style: AppTypography.body(large ? 15 : 13, color: p.mut)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
          ],
        ),
      ),
    );
  }
}

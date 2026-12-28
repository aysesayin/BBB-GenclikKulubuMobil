import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/app_release.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Profil sekmesinin en altı (üyede ve misafirde aynı): erişilebilirlik bildirimi satırı, altında sürüm ve yayın
/// tarihi. Satıra dokununca WCAG 2.2 AA bildirimi alt sayfada açılır.
class AppInfoFooter extends StatelessWidget {
  const AppInfoFooter({super.key, this.margin = const EdgeInsets.fromLTRB(20, 8, 20, 24)});

  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final large = context.easyMode;
    final locale = Localizations.localeOf(context).languageCode;
    final small = AppTypography.body(large ? 15 : 13, weight: FontWeight.w600, color: p.mut, height: 1.4);
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            child: ColoredBox(
              color: p.sf,
              child: Pressable(
                onTap: () => showAccessibilitySheet(context),
                child: Container(
                  constraints: BoxConstraints(minHeight: large ? 64 : 58),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: large ? 44 : 36,
                        height: large ? 44 : 36,
                        decoration: BoxDecoration(color: p.grnS, borderRadius: BorderRadius.circular(AppRadii.sm)),
                        alignment: Alignment.center,
                        child: AppIcon(AppIcons.check, size: large ? 24 : 20, color: p.grnT, strokeWidth: 2.6),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UnbrokenText(l.aboutA11yTitle, style: AppTypography.body(large ? 18 : 15, weight: FontWeight.w800, color: p.ink)),
                            const SizedBox(height: 2),
                            Text(l.aboutA11yRowSub, style: small),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Sürüm cihazdan okunur (ilk açılışta bir an boş kalabilir); yayın tarihi pakete gömülüdür.
          FutureBuilder<String>(
            future: AppRelease.version(),
            builder: (context, snap) => switch (snap.data) {
              final v? when v.isNotEmpty => Text(l.aboutVersion(v), textAlign: TextAlign.center, style: small),
              _ => const SizedBox.shrink(),
            },
          ),
          Text(l.aboutReleaseDate(Fmt.fullDate(AppRelease.date, locale)), textAlign: TextAlign.center, style: small),
        ],
      ),
    );
  }
}

/// Erişilebilirlik bildirimi: uyulan standart (WCAG 2.2 AA), uygulamada sunulanlar, son değerlendirme tarihi ve
/// sorun bildirme yolu. Destek oturum istediğinden misafire düğme gösterilmez.
Future<void> showAccessibilitySheet(BuildContext context) => AppSheet.show<void>(context, builder: (_) => const _A11ySheet());

class _A11ySheet extends StatelessWidget {
  const _A11ySheet();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final guest = context.select<SessionController, bool>((s) => s.isGuest);
    final body = AppTypography.body(15, weight: FontWeight.w600, color: p.ink, height: 1.5);
    Widget bullet(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(top: 2, end: 10),
              child: AppIcon(AppIcons.check, size: 16, color: p.grnT, strokeWidth: 2.8),
            ),
          ),
          Expanded(child: Text(text, style: body)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.aboutA11yTitle, style: AppTypography.display(24, color: p.ink)),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: p.grnS, borderRadius: BorderRadius.circular(14)),
            child: Text('WCAG 2.2 AA', style: AppTypography.body(13, weight: FontWeight.w900, color: p.grnT)),
          ),
        ),
        const SizedBox(height: 14),
        Text(l.aboutA11yIntro, style: body),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(l.aboutA11yFeaturesTitle, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
        ),
        const SizedBox(height: 10),
        bullet(l.aboutA11yFeatureReader),
        bullet(l.aboutA11yFeatureTextSize),
        bullet(l.aboutA11yFeatureContrast),
        bullet(l.aboutA11yFeatureTargets),
        bullet(l.aboutA11yFeatureOptions),
        const SizedBox(height: 10),
        Text(
          l.aboutA11yReviewed(Fmt.fullDate(AppRelease.a11yReviewDate, locale)),
          style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
        ),
        const SizedBox(height: 14),
        Text(l.aboutA11yFeedback, style: body),
        const SizedBox(height: 20),
        if (!guest) ...[
          AppButton(
            label: l.aboutA11yContact,
            size: AppButtonSize.medium,
            onPressed: () {
              final router = GoRouter.of(context);
              Navigator.of(context).pop();
              unawaited(router.push(Routes.support));
            },
          ),
          const SizedBox(height: 8),
        ],
        AppButton(
          label: l.commonClose,
          variant: AppButtonVariant.outlineInk,
          size: AppButtonSize.medium,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

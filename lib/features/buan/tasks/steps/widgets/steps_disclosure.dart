import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../l10n/l10n.dart';

/// Adım izinlerinden önceki bilgilendirme (Google Play'in sağlık verisi kuralı): hangi veri okunur, ne için kullanılır,
/// nereye gönderilir. İzin soruları ancak [onAccept]'ten sonra çıkar; geri dönmek ya da [onDecline] onay sayılmaz.
class StepsDisclosure extends StatelessWidget {
  const StepsDisclosure({super.key, required this.onAccept, required this.onDecline, required this.onPrivacy});

  final VoidCallback onAccept, onDecline, onPrivacy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              AppBackHeader(title: l.taskStepsTitle),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: AppCard(
                  radius: AppRadii.xl,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIcon(AppIcons.steps, size: 36, color: p.grnT),
                      const SizedBox(height: 12),
                      Semantics(
                        header: true,
                        child: Text(l.taskStepsDisclosureTitle, style: AppTypography.display(24, color: p.ink)),
                      ),
                      const SizedBox(height: 14),
                      _Point(icon: AppIcons.steps, text: ios ? l.taskStepsDisclosureReadIos : l.taskStepsDisclosureRead),
                      const SizedBox(height: 14),
                      _Point(icon: AppIcons.trophy, text: l.taskStepsDisclosureUse),
                      const SizedBox(height: 14),
                      _Point(icon: AppIcons.lock, text: l.taskStepsDisclosureLimits),
                      const SizedBox(height: 10),
                      AppButton.text(label: l.taskStepsDisclosurePrivacy, onPressed: onPrivacy, size: AppButtonSize.small, expand: false),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppButton(label: l.taskStepsDisclosureAccept, onPressed: onAccept),
              const SizedBox(height: 8),
              AppButton.text(label: l.taskStepsDisclosureDecline, onPressed: onDecline),
            ],
          ),
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final String icon, text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: AppIcon(icon, size: 20, color: p.grnT),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: AppTypography.body(15, color: p.ink, height: 1.4))),
      ],
    );
  }
}

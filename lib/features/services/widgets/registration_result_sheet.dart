import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Kayıt sonucunun türü: [done] kesin kayıt (yeşil), [waitlist] yedek liste (sarı; "tamamlandı" denmez).
enum RegistrationResultKind { done, waitlist }

/// Kayıt bitince açılan sonuç sayfası (site `KayitSonucKarti`, kullanıcı kararı 2026-12-30): büyük ikon, başlık,
/// tek cümle ve durum rozeti. [onApplications] verilirse "Başvurularım" düğmesi çıkar; yoksa tek düğme kapatır
/// (çağıran zaten oraya götürüyorsa).
Future<void> showRegistrationResult(
  BuildContext context, {
  required RegistrationResultKind kind,
  required String program,
  bool free = false,
  VoidCallback? onApplications,
}) => AppSheet.show<void>(
  context,
  builder: (ctx) => _ResultBody(kind: kind, program: program, free: free, onApplications: onApplications),
);

class _ResultBody extends StatelessWidget {
  const _ResultBody({required this.kind, required this.program, required this.free, required this.onApplications});

  final RegistrationResultKind kind;
  final String program;
  final bool free;
  final VoidCallback? onApplications;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final done = kind == RegistrationResultKind.done;
    final (bg, accent, fg) = done ? (p.successSoft, p.success, p.successText) : (p.warningSoft, p.warning, p.warningText);
    final title = done ? l.svcFreeDoneTitle : l.eventWaitlisted;
    final body = done ? l.svcResultDoneBody(program) : l.svcResultWaitBody(program);
    final badge = done ? (free ? l.svcResultBadgeFree : l.svcResultBadge) : l.svcResultWaitBadge;
    final apps = onApplications;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            key: ValueKey('registration-result-${kind.name}'),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: accent, width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: AppIcon(done ? AppIcons.check : AppIcons.clock, size: 36, color: done ? Colors.white : p.ink, strokeWidth: 3),
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text(title, textAlign: TextAlign.center, style: AppTypography.display(28, color: p.ink)),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(16, weight: FontWeight.w800, height: 1.4, color: p.ink),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    badge,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(13, weight: FontWeight.w900, color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (apps != null) ...[
          AppButton(
            label: l.svcAppsTitle,
            onPressed: () {
              Navigator.of(context).pop();
              apps();
            },
          ),
          const SizedBox(height: 8),
          AppButton.text(label: l.commonClose, onPressed: () => Navigator.of(context).pop()),
        ] else
          AppButton(label: l.svcAppsTitle, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

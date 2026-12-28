import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'events_icons.dart';

/// Ödeme sonrası bildirimin tonu: [success] ödeme alındı (yeşil), [waiting] ödeme bekliyor (sarı),
/// [checking] sonuç bekleniyor (turkuaz), [failed] ödeme yapılamadı, başvuru iptal (kırmızı).
enum PaymentNoticeTone { success, waiting, checking, failed }

/// Başvuru ödemesinden sonra ekranın altında çıkan bildirim. Uygulamanın koyu snackbar'ı yerine tona göre renkli kart:
/// solda ikon, başlık, açık bir cümle, varsa bankanın / sunucunun gerekçesi, isteğe bağlı eylem ve sağ üstte kapatma (×).
/// Eylemi olsa da [duration] sonra kendiliğinden kapanır: tam ekran detaydan çıkınca başka sayfada asılı kalmaz.
/// Erişilebilirlik gereği kapanmaması istenmişse (`context.keepMessagesOpen`) kişi × ile kapatır.
abstract final class PaymentNotice {
  static const duration = Duration(seconds: 10);

  static void show(
    BuildContext context, {
    required PaymentNoticeTone tone,
    required String title,
    required String body,
    String? detail,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final p = context.palette;
    final messenger = ScaffoldMessenger.of(context);
    final colors = _NoticeColors.of(p, tone);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: colors.bg,
          elevation: 6,
          padding: EdgeInsets.zero,
          duration: duration,
          // Ekran okuyucu, Kolay Mod ya da "Mesajlar kendiliğinden kapanmasın" ayarında kişi kapatana dek kalır
          // (WCAG 2.2.1).
          persist: context.keepMessagesOpen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            side: BorderSide(color: colors.accent.withValues(alpha: .45), width: 1.5),
          ),
          content: _NoticeBody(
            colors: colors,
            icon: switch (tone) {
              PaymentNoticeTone.success => AppIcons.check,
              PaymentNoticeTone.waiting => AppIcons.clock,
              PaymentNoticeTone.checking => AppIcons.info,
              PaymentNoticeTone.failed => EventIcons.alert,
            },
            title: title,
            body: body,
            detail: (detail ?? '').trim().isEmpty ? null : detail!.trim(),
            actionLabel: onAction == null ? null : actionLabel,
            onAction: onAction == null
                ? null
                : () {
                    messenger.hideCurrentSnackBar();
                    onAction();
                  },
            onClose: messenger.hideCurrentSnackBar,
          ),
        ),
      );
  }
}

class _NoticeColors {
  const _NoticeColors({required this.bg, required this.accent, required this.fg});

  factory _NoticeColors.of(AppPalette p, PaymentNoticeTone tone) => switch (tone) {
    PaymentNoticeTone.success => _NoticeColors(bg: p.successSoft, accent: p.success, fg: p.successText),
    PaymentNoticeTone.waiting => _NoticeColors(bg: p.warningSoft, accent: p.warning, fg: p.warningText),
    PaymentNoticeTone.checking => _NoticeColors(bg: p.tealS, accent: p.tealB, fg: p.teal),
    PaymentNoticeTone.failed => _NoticeColors(bg: p.errorSoft, accent: p.error, fg: p.errorText),
  };

  /// Kart zemini, çerçeve / ikon kutusu vurgusu, ikon rengi.
  final Color bg, accent, fg;
}

class _NoticeBody extends StatelessWidget {
  const _NoticeBody({
    required this.colors,
    required this.icon,
    required this.title,
    required this.body,
    required this.detail,
    required this.actionLabel,
    required this.onAction,
    required this.onClose,
  });

  final _NoticeColors colors;
  final String icon, title, body;
  final String? detail, actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = actionLabel;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 4, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Color.alphaBlend(colors.accent.withValues(alpha: .22), colors.bg),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 19, color: colors.fg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: AppTypography.body(14, weight: FontWeight.w700, height: 1.4, color: p.ink),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      detail!,
                      style: AppTypography.body(13, weight: FontWeight.w700, height: 1.35, color: p.mut),
                    ),
                  ],
                  if (label != null) ...[
                    const SizedBox(height: 12),
                    AppButton(
                      label: label,
                      onPressed: onAction,
                      variant: AppButtonVariant.outlineInk,
                      size: AppButtonSize.small,
                      expand: false,
                    ),
                  ],
                ],
              ),
            ),
          ),
          AppIconButton(
            icon: AppIcons.close,
            semanticLabel: context.l10n.commonClose,
            iconSize: 18,
            color: p.ink,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

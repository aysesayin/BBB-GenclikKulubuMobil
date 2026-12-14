import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/auth/first_day_task.dart';
import '../../../l10n/l10n.dart';
import '../view_model/live_first_day.dart';

/// "İlk günün" satırı: pastel ikon karosu + başlık/alt yazı + BUAN rozeti.
/// Tamamlanınca karo yeşil tik olur, metin solar, rozet "Tamamlandı" der.
/// Tutar bilinmiyorsa (canlı: görevin BU'AN ödülü yok ya da okunamadı) rozet çizilmez; sunucu metni olmayan canlı
/// kalemin başlığı ve alt yazısı dilden ([liveCopy]).
class FirstDayTaskCard extends StatelessWidget {
  const FirstDayTaskCard({super.key, required this.task, required this.done, required this.onTap});

  final FirstDayTask task;
  final bool done;
  final VoidCallback onTap;

  /// API'deki ikon anahtarı → tasarım ikonu.
  static String iconOf(String key) => switch (key) {
        'tag' => AppIcons.tag,
        'qr' => AppIcons.qr,
        'gift' => AppIcons.gift,
        'bell' => AppIcons.bell,
        'steps' => AppIcons.steps,
        'calendar' => AppIcons.calendar,
        _ => AppIcons.sparkle,
      };

  /// Canlı kalemlerin ([LiveFirstDay]) başlığı ve alt yazısı.
  static (String, String) liveCopy(AppLocalizations l, String id) => switch (id) {
        LiveFirstDay.dealId => (l.onbFirstDayDealTitle, l.onbFirstDayDealSub),
        LiveFirstDay.qrId => (l.onbFirstDayQrTitle, l.onbFirstDayQrSub),
        LiveFirstDay.inviteId => (l.onbFirstDayInviteTitle, l.onbFirstDayInviteSub),
        _ => (id, ''),
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final tile = switch (task.icon) {
      'tag' => p.tile2,
      'qr' => p.tile4,
      'gift' => p.tile1,
      _ => p.tile3,
    };
    final (title, subtitle) = task.title.isNotEmpty ? (task.title, task.subtitle) : liveCopy(l, task.id);
    final reward = task.reward > 0;
    final amount = Fmt.signed(task.reward);
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.fromLTRB(14, easy ? 16 : 12, 14, easy ? 16 : 12),
      semanticLabel: done
          ? l.onbFirstDayDoneSemantics(title)
          : (reward ? l.onbFirstDayTaskSemantics(title, amount) : title),
      child: ExcludeSemantics(
        child: Row(
          children: [
            AnimatedContainer(
              duration: AppDurations.fast,
              width: easy ? 60 : 54,
              height: easy ? 60 : 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: done ? p.successSoft : tile, borderRadius: BorderRadius.circular(AppRadii.tile)),
              child: AppIcon(
                done ? AppIcons.check : iconOf(task.icon),
                size: 26,
                color: done ? p.successText : p.onTile,
                strokeWidth: done ? 3 : 2,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Dar ekranda / büyük yazıda sözcükler harf ortasından bölünmez; gerekirse yazı biraz küçülür.
                  UnbrokenText(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(easy ? 17 : 16, weight: FontWeight.w900, height: 1.2, color: done ? p.mut : p.ink).copyWith(
                      decoration: done ? TextDecoration.lineThrough : null,
                      decorationColor: p.mut,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    UnbrokenText(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(13, height: 1.3, color: p.mut)),
                  ],
                ],
              ),
            ),
            if (done) ...[
              const SizedBox(width: 10),
              BuanPointsBadge.text(l.onbFirstDayDone, background: p.successSoft, foreground: p.successText, fontSize: 12),
            ] else if (reward) ...[
              const SizedBox(width: 10),
              BuanPointsBadge(points: task.reward, height: 28, fontSize: 14),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/buan_task_section.dart';

/// Sunucuda karşılığı olmayan (yalnız "Yakında" görevi olan) bölümün tasarımdaki adı.
String buanSectionTitle(AppLocalizations l, String id) => switch (id) {
  BuanTaskSection.daily => l.buanGroupDaily,
  BuanTaskSection.weekly => l.buanGroupWeekly,
  BuanTaskSection.once => l.buanGroupOnce,
  _ => l.buanGroupCampaign,
};

/// Bölüm başlığı: "Günlük" + sağda not ("Gece 00:00'da yenilenir").
class BuanGroupHeader extends StatelessWidget {
  const BuanGroupHeader({super.key, required this.title, required this.note});

  final String title, note;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              // Not ile yan yana dar kalınca başlık harf ortasından bölünmez ("Kampanyala|r"), biraz küçülür.
              child: UnbrokenText(title, style: AppTypography.display(20, color: p.ink)),
            ),
          ),
          if (note.isNotEmpty)
            Flexible(
              child: Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
              ),
            ),
        ],
      ),
    );
  }
}

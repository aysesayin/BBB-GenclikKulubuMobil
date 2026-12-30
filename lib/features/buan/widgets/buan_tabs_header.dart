import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/services/live/mappers/buan_mappers.dart';
import '../../../l10n/l10n.dart';
import '../view_model/buan_task_section.dart';

/// Bölümün adı uygulamanın dilinde (sunucu yalnız grup kodunu verir).
String buanSectionTitle(AppLocalizations l, String id) => switch (id) {
  BuanTaskSection.daily => l.buanGroupDaily,
  BuanTaskSection.weekly => l.buanGroupWeekly,
  BuanTaskSection.once => l.buanGroupOnce,
  _ => l.buanGroupCampaign,
};

/// Bölümün notu ("Gece 00:00'da yenilenir"); bilinen bölümde uygulamanın dilinde, ötekinde sunucudan gelen.
String buanSectionNote(AppLocalizations l, BuanTaskSection s) => switch (s.id) {
  BuanTaskSection.daily => l.buanGroupNoteDaily,
  BuanTaskSection.weekly => l.buanGroupNoteWeekly,
  _ => s.group?.note ?? '',
};

/// Görevin sıklığı uygulamanın dilinde: "Günde 1", "3 günde 1", "Haftada 2"… (`BuanMappers.frequency` ve örnek veri bu
/// biçimde yazar). Biçime uymayan metin olduğu gibi kalır.
String buanFrequencyText(AppLocalizations l, String text) {
  String? n(String pattern) => RegExp('^$pattern\$').firstMatch(text)?.group(1);
  if (text == 'Günde 1') return l.buanFreqDaily;
  if (text == '1 kez') return l.buanFreqOnce;
  if (text == BuanMappers.gamesSubtitle) return l.gameDayHint;
  if (n(r'(\d+) günde 1') case final d?) return l.buanFreqEveryDays(d);
  if (n(r'Haftada (\d+)') case final t?) return l.buanFreqPerWeek(t);
  if (n(r'(\d+) haftada 1') case final w?) return l.buanFreqEveryWeeks(w);
  if (n(r'Ayda (\d+)') case final t?) return l.buanFreqPerMonth(t);
  return text;
}

/// Görevin adı: kurumun yazdığı ad olduğu gibi; uygulamanın kurduğu "Oyna Kazan" satırı uygulamanın dilinde.
String buanTaskTitle(AppLocalizations l, String title) => title == BuanMappers.gamesTitle ? l.gameDayTaskTitle : title;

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

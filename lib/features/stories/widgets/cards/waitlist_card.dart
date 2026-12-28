part of '../story_art.dart';

/// Sıra sende zemini: mercan (acil ama sakin; fırsatın pembesinden ve kursun sarısından ayrı).
const _Look _waitlistLook = (
  colors: [Color(0xFF5A1712), Color(0xFFB0372A), Color(0xFFEE7B5F)],
  accent: Color(0xFFFFC9B9),
);

/// "Yer açıldı" kartı (bekleme listesi teklifi): mercan dairede onay işareti, "Sana yer açıldı", program adı, dalın
/// ikonuyla tesis ve grup; altta büyük kalan süre ("23 saat kaldı"), son onay anı ("Son onay: yarın 18:00") ve teklif
/// anı biliniyorsa ([StorySlide.publishedAt]) kalan sürenin ince çubuğu. Süre geçtiyse "Süre doldu".
class _WaitlistCard extends StatelessWidget {
  const _WaitlistCard({required this.slide});

  final StorySlide slide;

  static const size = Size(340, 190);
  static const _coral = Color(0xFFD2412F);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = _lang(context);
    final now = DateTime.now();
    final ends = slide.endsAt;
    final left = ends?.difference(now);
    // Kalan süre: iki günden çoksa gün, bir saatten çoksa saat, değilse dakika.
    final (count, unit) = switch (left) {
      null => ('', ''),
      Duration(inMinutes: <= 0) => ('0', l.svcOfferExpired),
      Duration(inHours: >= 48, inDays: final d) => ('$d', l.storyWaitlistDaysLeft(d)),
      Duration(inHours: final h) when h >= 1 => ('$h', l.storyWaitlistHoursLeft(h)),
      Duration(inMinutes: final m) => ('$m', l.storyWaitlistMinutesLeft(m)),
    };
    final due = ends == null ? '' : _due(l, ends.toLocal(), now, lang);
    // Kalan sürenin payı: teklif anından son yanıt anına.
    final from = slide.publishedAt;
    final share = from == null || ends == null || !ends.isAfter(from)
        ? null
        : (left!.inSeconds / ends.difference(from).inSeconds).clamp(0.0, 1.0);
    final meta = [slide.place, slide.stamp].where((s) => s.trim().isNotEmpty).join(' · ');
    // Canlıdaki dal anahtarı ikon tablosundakinden farklı olabilir: `cimnastik` → `jimnastik`, `tenis` → `tennis`.
    final icon = slide.motif.isEmpty
        ? AppIcons.pin
        : SvcIcons.of(switch (slide.motif) {
            'cimnastik' => 'jimnastik',
            'tenis' => 'tennis',
            final branch => branch,
          });
    return PhysicalModel(
      color: _paper,
      elevation: 18,
      shadowColor: _shadow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: _coral, shape: BoxShape.circle),
                  child: const AppIcon(AppIcons.check, size: 24, color: _paper, strokeWidth: 2.6),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.upper(l.storyWaitlistHeadline),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _caps(11.5, _coral),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        slide.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(17, weight: FontWeight.w900, color: _ink, height: 1.15),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            AppIcon(icon, size: 14, color: _muted, strokeWidth: 2.2),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(12.5, weight: FontWeight.w700, color: _muted, height: 1.25),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const Spacer(),
            if (count.isNotEmpty)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.bottomStart,
                      child: Text(count, maxLines: 1, style: AppTypography.display(54, color: _coral, height: 1)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          unit,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body(16, weight: FontWeight.w900, color: _ink, height: 1.2),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          due,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body(12.5, weight: FontWeight.w700, color: _muted, height: 1.25),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            if (share != null) ...[
              const SizedBox(height: 12),
              Container(
                height: 6,
                decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(3)),
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: share,
                  child: Container(
                    decoration: BoxDecoration(color: _coral, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "Son onay: yarın 18:00" (bugün, yarın ya da gün ve ay).
  static String _due(AppLocalizations l, DateTime at, DateTime now, String lang) {
    final days = (DateTime(at.year, at.month, at.day).difference(DateTime(now.year, now.month, now.day)).inHours / 24)
        .round();
    final day = switch (days) {
      0 => l.storyWaitlistToday,
      1 => l.storyWaitlistTomorrow,
      _ => Fmt.dayMonth(at, lang),
    };
    return l.storyWaitlistConfirmBy(day, Fmt.time(at, lang));
  }
}

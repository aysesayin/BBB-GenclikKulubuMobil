part of '../story_art.dart';

/// Sıradaki dersin zemini: akşam mavisi (kurs kartının sıcak turuncusundan ayrı).
const _Look _lessonLook = (colors: [Color(0xFF0E2A5C), Color(0xFF2456A8), Color(0xFF5B95E6)], accent: Color(0xFFB9D6FF));

/// Sıradaki ders kartı ('lesson' segmenti): üstte dalın renginde dairede dal ikonu, büyük harfle gün ("BUGÜN", "YARIN"
/// ya da haftanın günü) ve altında tarih, sağda kalan süre ("2 sa sonra"); altta büyük ders saati ("17:00–18:00"),
/// program adı (yoksa kategori) ve iğneli tesis. Gün ve kalan süre çizildiği ana göre ([StorySlide.startsAt],
/// [StorySlide.endsAt]); ders başladıysa "Şimdi".
class _LessonCard extends StatelessWidget {
  const _LessonCard({required this.slide});

  final StorySlide slide;

  static const size = Size(340, 200);

  /// Gün ve altındaki tarih: bugün ya da yarın ("15 Aralık Salı"), yoksa haftanın günü (tam adı) ve "17 Aralık".
  static ({String day, String date}) _day(AppLocalizations l, DateTime at, DateTime now, String lang) {
    final day = DateTime(at.year, at.month, at.day);
    final near = switch (day) {
      _ when day == DateTime(now.year, now.month, now.day) => l.storyLessonToday,
      _ when day == DateTime(now.year, now.month, now.day + 1) => l.storyLessonTomorrow,
      _ => null,
    };
    return near == null
        ? (day: Fmt.pattern('EEEE', lang).format(at), date: Fmt.dayMonth(at, lang))
        : (day: near, date: Fmt.pattern('MMMMEEEEd', lang).format(at));
  }

  /// Derse kalan süre: dakika, saat ya da gün; ders sürüyorsa "Şimdi", bittiyse boş.
  static String _countdown(AppLocalizations l, DateTime start, DateTime? end, DateTime now) {
    if (!now.isBefore(start)) return end == null || now.isBefore(end) ? l.storyLessonNow : '';
    final minutes = start.difference(now).inMinutes;
    if (minutes < 60) return l.storyLessonInMinutes(math.max(minutes, 1));
    if (minutes < 24 * 60) return l.storyLessonInHours((minutes / 60).round());
    final days = DateTime(start.year, start.month, start.day).difference(DateTime(now.year, now.month, now.day));
    return l.storyLessonInDays((days.inHours / 24).round());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = _lang(context);
    final now = DateTime.now();
    final start = slide.startsAt?.toLocal(), end = slide.endsAt?.toLocal();
    final color = _Course._color(slide.motif);
    // Canlıdaki dal anahtarı ikon tablosundakinden farklı olabilir: `cimnastik` → `jimnastik`, `tenis` → `tennis`.
    final icon = SvcIcons.of(switch (slide.motif) {
      'cimnastik' => 'jimnastik',
      'tenis' => 'tennis',
      final branch => branch,
    });
    final (:day, :date) = start == null ? (day: '', date: '') : _day(l, start, now, lang);
    final time = start == null ? slide.stamp : [Fmt.time(start, lang), if (end != null) Fmt.time(end, lang)].join('–');
    final left = start == null ? '' : _countdown(l, start, end, now);
    return PhysicalModel(
      color: _paper,
      elevation: 18,
      shadowColor: _shadow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  child: AppIcon(icon, size: 26, color: _paper, strokeWidth: 2.1),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (day.isNotEmpty) Text(context.upper(day), maxLines: 1, overflow: TextOverflow.ellipsis, style: _caps(13, color)),
                      if (date.isNotEmpty)
                        Text(
                          date,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body(13, weight: FontWeight.w800, color: _muted, height: 1.3),
                        ),
                    ],
                  ),
                ),
                if (left.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 128),
                    child: _Chip(icon: AppIcons.clock, text: left, color: color, fill: color.withValues(alpha: .12)),
                  ),
                ],
              ],
            ),
            const Spacer(),
            if (time.isNotEmpty)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(time, maxLines: 1, style: AppTypography.display(46, color: _ink, height: 1)),
              ),
            const SizedBox(height: 8),
            Text(
              slide.title.isNotEmpty ? slide.title : slide.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(16, weight: FontWeight.w900, color: _ink, height: 1.2),
            ),
            if (slide.place.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const AppIcon(AppIcons.pin, size: 15, color: _muted, strokeWidth: 2.2),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      slide.place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: _muted, height: 1.2),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

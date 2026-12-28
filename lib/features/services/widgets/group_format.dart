import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/services/program_application.dart';
import '../../../data/models/services/session.dart';
import '../../../data/models/services/sports.dart';
import '../../../l10n/l10n.dart';

/// Program grubu metinleri (gün, saat, yaş, ders sayısı) ve kalan yer rozeti: program sayfası, başvuru ve branş seçimi
/// aynı dili konuşsun.
abstract final class GroupFormat {
  static bool _valid(int d) => d >= 1 && d <= 7;

  /// 2024-01-01 Pazartesi: gün numarası 1–7 → tarih.
  static DateTime _date(int d) => DateTime(2024, 1, d);

  /// 1–7 (Pazartesi–Pazar) → "Cmt-Paz".
  static String days(BuildContext context, List<int> days) {
    final f = Fmt.pattern('E', Localizations.localeOf(context).toString());
    return days.where(_valid).map((d) => f.format(_date(d)).replaceAll('.', '')).join('-');
  }

  /// 1–7 → "Cumartesi ve Pazar", "Pazartesi, Çarşamba ve Cuma".
  static String daysLong(BuildContext context, List<int> days) {
    final f = Fmt.pattern('EEEE', Localizations.localeOf(context).toString());
    final names = [for (final d in days.where(_valid)) f.format(_date(d))];
    if (names.length < 2) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} ${context.l10n.pdAnd} ${names.last}';
  }

  /// "12:00" + "13:00" → "12:00–13:00".
  static String time(String start, String end) => [start, end].where((s) => s.isNotEmpty).join('–');

  /// "7–9 yaş", "18+ yaş", "12 yaş ve altı"; sınır yoksa boş.
  static String ages(AppLocalizations l, int? min, int? max) => switch ((min, max)) {
    (final a?, final b?) => l.svcSportsAgeRange('$a', '$b'),
    (final a?, null) => l.svcSportsAgeFrom('$a'),
    (null, final b?) => l.svcSportsAgeUpTo('$b'),
    _ => '',
  };

  /// Yaş grubunun adı uygulamanın dilinde: canlıda kimlik sınırları taşır (`age-7-9`, `age-18-x`); taşımıyorsa kendi adı.
  static String ageGroup(AppLocalizations l, AgeGroup g) {
    final m = RegExp(r'^age-(\d+|x)-(\d+|x)$').firstMatch(g.id);
    if (m == null) return g.label;
    final text = ages(l, int.tryParse(m.group(1)!), int.tryParse(m.group(2)!));
    return text.isEmpty ? l.svcSportsAllAges : text;
  }

  /// "Cmt-Paz · 12:00–13:00".
  static String schedule(BuildContext context, List<int> dayList, String start, String end) =>
      [days(context, dayList), time(start, end)].where((s) => s.isNotEmpty).join(' · ');

  /// Grup kartının başlığı: günler uzun ("Cumartesi ve Pazar"); gün yoksa sunucudaki grup adı.
  static String heading(BuildContext context, ApplicationGroup g) {
    final d = daysLong(context, g.days);
    return d.isEmpty ? g.name : d;
  }

  /// Seans tek cinsiyete açıksa "Yalnız kadınlar" / "Yalnız erkekler"; herkese açıksa boş.
  static String gender(AppLocalizations l, ApplicationGroup g) => switch (g.gender) {
    Gender.female => l.pdGroupWomenOnly,
    Gender.male => l.pdGroupMenOnly,
    _ => '',
  };

  /// Grubun ritmi: "Yalnız kadınlar · Haftada 2 gün · 8 ders" (bilinmeyen parça atlanır).
  static String rhythm(AppLocalizations l, ApplicationGroup g) => [
    if (gender(l, g).isNotEmpty) gender(l, g),
    if (g.days.where(_valid).isNotEmpty && g.lessonDates.length != 1) l.pdPerWeek(g.days.where(_valid).length),
    if (g.lessonDates.isNotEmpty) l.pdLessonCount(g.lessonDates.length),
  ].join(' · ');

  /// Tek satır (alt çubuk, ekran okuyucu): "7–9 yaş · Yalnız kadınlar · Cmt-Paz · 12:00–13:00"; yaş da program da
  /// yoksa grup adı.
  static String label(BuildContext context, ApplicationGroup g) {
    final l = context.l10n;
    final s = [ages(l, g.minAge, g.maxAge), gender(l, g), schedule(context, g.days, g.start, g.end)].where((s) => s.isNotEmpty).join(' · ');
    return s.isEmpty ? g.name : s;
  }

  /// Gruplardaki farklı gün kümeleri (ilk görülme sırasıyla), ör. [[2, 4], [6, 7]].
  static List<List<int>> daySets(List<ApplicationGroup> groups) {
    final seen = <String, List<int>>{};
    for (final g in groups) {
      final d = [...g.days.where(_valid)]..sort();
      if (d.isNotEmpty) seen.putIfAbsent(d.join(','), () => d);
    }
    return seen.values.toList();
  }

  /// Programın gün özeti gruplara göre, her seçenek kendi satırında: "Sal-Per\nya da Cmt-Paz" (dar sütunda "Cmt-" /
  /// "Paz" diye tireden bölünmesin); gruplarda gün yoksa boş.
  static String dayOptions(BuildContext context, List<ApplicationGroup> groups) =>
      daySets(groups).map((d) => days(context, d)).join('\n${context.l10n.pdOr} ');

  /// Grupların saati: hepsinde aynıysa o saat, farklıysa "Saat gruba göre"; saat yoksa boş.
  static String timeSummary(AppLocalizations l, List<ApplicationGroup> groups) {
    final times = {for (final g in groups) time(g.start, g.end)}..remove('');
    return switch (times.length) {
      0 => '',
      1 => times.single,
      _ => l.pdTimeByGroup,
    };
  }

  /// Bir grubun katılacağı ders sayısı: hepsinde aynıysa "8 ders", farklıysa "Gruba göre 6–8 ders"; ders tarihi
  /// bilinmiyorsa null.
  static String? lessonCount(AppLocalizations l, List<ApplicationGroup> groups) {
    final counts = [for (final g in groups) if (g.lessonDates.isNotEmpty) g.lessonDates.length]..sort();
    if (counts.isEmpty) return null;
    return counts.first == counts.last ? l.pdLessonCount(counts.first) : l.pdLessonCountRange('${counts.first}', '${counts.last}');
  }
}

/// Kalan yer rozeti: yer var (yeşil), dolu ama bekleme listesi açık (sarı), dolu (pembe).
class SpotsBadge extends StatelessWidget {
  const SpotsBadge({super.key, required this.left, this.waitlistOpen = false});

  final int left;
  final bool waitlistOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (label, bg, fg) = left > 0
        ? (l.svcApplyGroupLeft('$left'), p.grnS, p.grnT)
        : waitlistOpen
        ? (l.pdWaitlistBadge, p.yelS, p.warningText)
        : (l.svcApplyGroupFull, p.pinkS, p.pinkT);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
      // Büyük yazıda iki satıra iner, sığmazsa "…" ile biter (sessizce kesilmez, WCAG 1.4.4).
      child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(12, weight: FontWeight.w900, color: fg)),
    );
  }
}

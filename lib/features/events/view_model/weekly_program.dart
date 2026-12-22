import '../../../data/models/events/event_detail.dart';

/// Haftalık programın bir satırı ("şerit"): her hafta aynı günlerde tekrar eden ders ya da grup.
class WeeklyRow {
  const WeeklyRow({required this.id, this.name, required this.start, required this.end, required this.days, this.left, this.waitlistOpen = false});

  final String id;

  /// Grup adı; programın kendi gün/saatinde null.
  final String? name;

  /// "18:00", "19:00".
  final String start, end;

  /// 1=Pazartesi … 7=Pazar; tekrarsız, sıralı.
  final List<int> days;

  /// Kalan yer; bilinmiyorsa (seansla satılan program, kontenjansız) null.
  final int? left;
  final bool waitlistOpen;
}

/// Haftalık programda bir gün ve o gün ders yapan satırlar (saat sırasıyla).
typedef WeeklyDay = ({int weekday, List<WeeklyRow> rows});

/// Program sayfasındaki haftalık programın satırları; site `utils/haftalikProgram.ts` ile aynı kaynak sırası:
/// 1. program grupları (her hafta tekrar edenler; tek tarihli grup haftalık programa girmez),
/// 2. programın kendi ders günleri ve saati.
/// Sitedeki ara kaynak (SEANS modelinde haftalık seans düzeni, `seansDuzeni`) mobil modelde yok; o programlarda 2. adım
/// geçerlidir. Veri yalnız API'den; satır yoksa bölüm çizilmez.
abstract final class WeeklyProgram {
  static List<int> _days(Iterable<int> days) => ({for (final d in days) if (d >= 1 && d <= 7) d}.toList()..sort());

  static String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static int _compare(WeeklyRow a, WeeklyRow b) {
    final byStart = a.start.compareTo(b.start);
    if (byStart != 0) return byStart;
    final byDay = (a.days.firstOrNull ?? 8) - (b.days.firstOrNull ?? 8);
    return byDay != 0 ? byDay : (a.name ?? '').compareTo(b.name ?? '');
  }

  static List<WeeklyRow> rows(EventDetail e) {
    final groups = [for (final g in e.groups) if (_days(g.days).isNotEmpty) g];
    if (groups.isNotEmpty) {
      return [
        for (final g in groups)
          WeeklyRow(id: g.id, name: g.name, start: g.start, end: g.end, days: _days(g.days), left: g.left, waitlistOpen: g.waitlistOpen),
      ]..sort(_compare);
    }
    final days = _days(e.days);
    final end = e.endsAt;
    final hasTime = e.startsAt.hour != 0 || e.startsAt.minute != 0;
    if (days.isEmpty || !hasTime) return const [];
    return [
      WeeklyRow(
        id: 'program',
        start: _hhmm(e.startsAt),
        end: end == null ? '' : _hhmm(end),
        days: days,
        left: e.sessionSale || e.capacity <= 0 ? null : (e.capacity - e.attendeeCount).clamp(0, e.capacity),
        waitlistOpen: e.waitlistOpen,
      ),
    ];
  }

  /// Ders olan her gün bir başlık, altında o günün satırları (site dar ekran listesi).
  static List<WeeklyDay> byDay(List<WeeklyRow> rows) {
    final out = <WeeklyDay>[];
    for (var d = 1; d <= 7; d++) {
      final dayRows = [for (final r in rows) if (r.days.contains(d)) r]..sort(_compare);
      if (dayRows.isNotEmpty) out.add((weekday: d, rows: dayRows));
    }
    return out;
  }
}

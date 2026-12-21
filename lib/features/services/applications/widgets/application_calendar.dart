import 'package:add_2_calendar/add_2_calendar.dart';

import '../../../../data/models/services/application.dart';

/// Kaydın takvime yazılacak dersleri. Saatler İstanbul duvar saatidir (sabit +03:00). Geçmiş dersler yazılmaz: ilk ders
/// [now] gününden sonraki (o gün dahil) ilk ders günüdür.
///
/// [perWeekday] false (Android): bütün günler tek etkinlikte (`BYDAY=TU,TH`). true (iOS): eklenti haftada tek gün
/// yineleyebildiği için her ders günü ayrı etkinlik. Kalan ders yoksa ya da takvim eksikse boş.
List<(int weekday, Event event)> applicationCalendarEvents(
  Application app, {
  required DateTime now,
  required bool perWeekday,
  String? note,
}) {
  final s = app.schedule;
  if (s == null || s.endTime.compareTo(s.startTime) <= 0) return const [];
  final days = {for (final d in s.weekdays) if (d >= DateTime.monday && d <= DateTime.sunday) d}.toList()..sort();
  final istanbul = now.toUtc().add(_offset);
  final today = DateTime.utc(istanbul.year, istanbul.month, istanbul.day);
  final last = _day(s.endsOn);
  final start = _day(s.startsOn);
  // Günü yazılmamış uzun dönem: hangi gün ders olduğu bilinmiyor.
  if (days.isEmpty && start != last) return const [];
  final from = start.isBefore(today) ? today : start;

  Event? build(List<int> weekdays) {
    var day = from;
    while (weekdays.isNotEmpty && !weekdays.contains(day.weekday)) {
      day = day.add(const Duration(days: 1));
    }
    if (day.isAfter(last)) return null;
    final until = last.add(const Duration(hours: 23, minutes: 59, seconds: 59)).subtract(_offset);
    return Event(
      title: app.title,
      location: [app.placeName, ?app.placeAddress].where((x) => x.isNotEmpty).join(', '),
      description: note,
      startDate: _at(day, s.startTime),
      endDate: _at(day, s.endTime),
      timeZone: 'Europe/Istanbul',
      recurrence: weekdays.isEmpty
          ? null
          : Recurrence(
              frequency: Frequency.weekly,
              endDate: until.toLocal(),
              rRule: 'FREQ=WEEKLY;BYDAY=${weekdays.map((d) => _byDay[d - 1]).join(',')};UNTIL=${_stamp(until)}',
            ),
    );
  }

  if (!perWeekday || days.length < 2) {
    final e = build(days);
    return e == null ? const [] : [(days.firstOrNull ?? start.weekday, e)];
  }
  return [
    for (final d in days)
      if (build([d]) case final e?) (d, e),
  ];
}

const _offset = Duration(hours: 3);
const _byDay = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// İstanbul gününün saati → cihazın yerel anı.
DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  return day.add(Duration(hours: int.tryParse(parts[0]) ?? 0, minutes: int.tryParse(parts[1]) ?? 0)).subtract(_offset).toLocal();
}

String _stamp(DateTime utc) {
  String two(int v) => '$v'.padLeft(2, '0');
  return '${utc.year}${two(utc.month)}${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

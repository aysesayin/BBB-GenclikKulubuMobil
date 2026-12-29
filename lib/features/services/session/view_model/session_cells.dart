import '../../../../data/models/services/session.dart';
import 'session_rules.dart';

/// [notOnSale]: program kayda kapalı (takvim `programKayitKodu`; açılmadı, satış bitti…) ya da seansın satışı kapalı.
enum CellKind { open, selected, full, ineligible, cancelled, maintenance, holiday, past, empty, notOnSale }

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Hücrenin türü; öncelik sırası: tatil / bakım / iptal, geçmiş, satış dışı, uygunluk, doluluk, seçim.
CellKind cellKindOf(
  SessionSlot? slot,
  SessionDay day, {
  required DateTime now,
  required String? selectedId,
  required RuleIssue? Function(SessionSlot slot) issueOf,
}) {
  if (day.status == DayStatus.holiday) return CellKind.holiday;
  if (slot == null) return day.status == DayStatus.maintenance ? CellKind.maintenance : CellKind.empty;
  return switch (slot.status) {
    SlotStatus.holiday => CellKind.holiday,
    SlotStatus.maintenance => CellKind.maintenance,
    SlotStatus.cancelled => CellKind.cancelled,
    _ when day.status == DayStatus.maintenance || day.status == DayStatus.closed => CellKind.maintenance,
    _ when !slot.start.isAfter(now) => CellKind.past,
    _ when slot.notOnSale => CellKind.notOnSale,
    _ when issueOf(slot) != null => CellKind.ineligible,
    _ when slot.isFull => CellKind.full,
    _ when slot.id == selectedId => CellKind.selected,
    _ => CellKind.open,
  };
}

/// Izgara her çizimde 7 × N hücre sorar: seanslar her taramada değil, hafta verisi değiştiğinde bir kez (gün, dakika)
/// dizinine konur (aynı hücrede birden çok seans varsa ilki).
class SlotIndex {
  SessionWeek? _week;
  final Map<(DateTime, int), SessionSlot> _slots = {};

  SessionSlot? at(SessionWeek? week, DateTime day, int minuteOfDay) {
    if (!identical(week, _week)) {
      _week = week;
      _slots.clear();
      for (final s in week?.slots ?? const <SessionSlot>[]) {
        _slots.putIfAbsent((_day(s.start), s.start.hour * 60 + s.start.minute), () => s);
      }
    }
    return _slots[(_day(day), minuteOfDay)];
  }
}

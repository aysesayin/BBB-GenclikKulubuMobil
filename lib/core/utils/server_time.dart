/// Sunucudan gelen tarihler tek yerden okunur. Backend iki ayrı şey döner:
/// - An (`DateTime`, `DateTimeOffset`): UTC, `2026-12-31T07:00:00Z`. Ekranda yerel saat görünür → [parseAn].
/// - Gün (`DateOnly`): `2026-12-31`. Saati ve saat dilimi yoktur, çevrilmez → [parseGun].
///
/// `lib/data/services/live` altında doğrudan `DateTime.parse` kullanılmaz (`test/data/server_time_usage_test.dart`).
library;

final _zone = RegExp(r'([zZ]|[+-]\d{2}(:?\d{2})?)$');

/// An → telefonun yerel saati. Saat dilimi işareti yoksa UTC kabul edilir (`Kind=Unspecified`). Saatsiz değer
/// (`2026-12-31`) an değil gündür, kaydırılmaz. Boş ya da okunamayan değerde null.
DateTime? parseAn(Object? v) {
  final s = v is String ? v.trim() : '';
  if (s.length <= 10) return parseGun(s);
  return DateTime.tryParse(_zone.hasMatch(s.substring(10)) ? s : '${s}Z')?.toLocal();
}

/// Gün → yerel gece yarısı. İlk 10 karakter okunur, saat dilimi çevrimi yapılmaz. Boş ya da okunamayan değerde null.
DateTime? parseGun(Object? v) {
  final s = v is String ? v.trim() : '';
  if (s.length < 10) return null;
  final d = DateTime.tryParse(s.substring(0, 10));
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Günlük içerikler (oyunlar, Günün Turu) için ortak gün anahtarı ve gün sayımı.
library;

import 'formatters.dart';

/// Gün sayımının başlangıcı (yerel takvim günü).
final dayEpoch = DateTime.utc(2026);

/// Yerel tarihin gün anahtarı: `2026-12-07`.
String dayKeyOf(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

/// Oyun ekranlarının başlığı ve paylaşım metni için gün anahtarının etiketi, Günün Turu kartıyla aynı biçimde
/// ([Fmt.dayMonth]): `2026-12-16` → "16 Aralık" (en: "December 16"). Anahtar boş ya da bozuksa boş metin.
String dayLabelOf(String dayKey, String locale) {
  final d = DateTime.tryParse(dayKey);
  return d == null ? '' : Fmt.dayMonth(d, locale);
}

/// Başlangıçtan bu yana geçen takvim günü (yaz saatinden etkilenmesin diye UTC tarih üzerinden).
int dayNumberOf(DateTime local) => DateTime.utc(local.year, local.month, local.day).difference(dayEpoch).inDays;

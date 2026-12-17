import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/utils/formatters.dart';

/// "Nerede Bu?" puanlama ve harita sabitleri (saf hesap; ekran ve VM ortak kullanır).
abstract final class WhereScoring {
  /// Bir turda alınabilecek en yüksek puan.
  static const maxPerRound = 1000;

  /// Bu uzaklığa kadar (dahil) tam puan.
  static const perfectMeters = 250;

  /// Bu uzaklıktan itibaren (dahil) puan yok; arası doğrusal azalır.
  static const zeroMeters = 5000;

  /// Tur puanı: ≤250 m → 1000, 250 m–5 km arası doğrusal, ≥5 km → 0.
  static int roundScore(int meters) {
    if (meters <= perfectMeters) return maxPerRound;
    if (meters >= zeroMeters) return 0;
    return (maxPerRound * (zeroMeters - meters) / (zeroMeters - perfectMeters)).round();
  }

  /// Oyunun en yüksek toplamı (tur sayısı × 1000).
  static int maxTotal(int rounds) => rounds * maxPerRound;

  /// "Doğru" için gereken en az toplam: en yüksek toplamın [percent] yüzdesi, yukarı yuvarlanır (3 tur, %50 → 1.500).
  /// Yüzde panelden gelir (`GameThreshold`, Nerede Bu? varsayılanı 50).
  static int goal(int rounds, int percent) => (maxTotal(rounds) * percent + 99) ~/ 100;

  /// Başarı ("doğru"): toplam ≥ [goal] (turu olmayan oyun başarısız).
  static bool isSuccess(int total, int rounds, {int percent = 50}) => rounds > 0 && total >= goal(rounds, percent);

  /// Sunucuya giden beyan metni (her zaman Türkçe), ör. "Nerede Bu? · 2.350 puan".
  static String summary(int total) => 'Nerede Bu? · ${Fmt.number(total)} puan';
}

/// Haritanın Bursa odağı: kent merkezi ve il sınırını kapsayan kutu (kamera merkezi bunun dışına çıkamaz).
abstract final class WhereMapArea {
  static const center = LatLng(40.19, 29.06);
  static const initialZoom = 10.0;
  static const minZoom = 8.0;
  static const maxZoom = 18.0;
  static final bounds = LatLngBounds(const LatLng(39.55, 28.05), const LatLng(40.70, 29.95));
}

/// Üst şeridin kaydırma kuralları (site `utils/bannerKaydirma.ts` ile aynı; sözleşme `mobil-banner.md` §2.5).
abstract final class BannerScroll {
  /// Titremesin diye bu kadar pikselden kısa kaydırma yön sayılmaz.
  static const directionThreshold = 8.0;

  /// GIZLENIR bölgesinin bir sonraki durumu. Ekranın tepesinde ([top]: bölgenin yüksekliği kadar) hep görünür; aşağı
  /// kaydırınca gizlenir, yukarı kaydırınca hemen geri gelir; odak şeritteyken gizlenmez ([focused]: klavye ya da ekran
  /// okuyucu).
  static bool hidden({required bool hidden, required double previous, required double current, required double top, required bool focused}) {
    if (focused || current <= top) return false;
    final delta = current - previous;
    if (delta >= directionThreshold) return true;
    if (delta <= -directionThreshold) return false;
    return hidden;
  }

  /// Kayan yazının bir tur süresi: metin uzadıkça hız aynı kalsın; çok kısa ve çok uzun metin sınırlı (12–60 sn).
  static Duration marqueeDuration(String text) => Duration(seconds: (text.length * 0.2).round().clamp(12, 60));
}

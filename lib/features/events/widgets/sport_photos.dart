/// Program sayfasının üst görseli için branş fotoğrafları: Unsplash'ten seçildi (Unsplash Lisansı, ticari kullanım
/// serbest), uygulamaya gömülü. Fotoğrafçılar ve bağlantılar `docs/GORSEL_KAYNAKLARI.md`'de. Programın kendi kapağı
/// varsa (panelden yüklenen, `EventDetail.coverUrl`) o gösterilir; bu fotoğraf yüklenirken yer tutar.
abstract final class SportPhotos {
  static const _dir = 'assets/images/sports';

  /// Spor dalı (`sporDaliSlug`), yoksa yürüyüş / kamp ikonu → fotoğraf yolu; eşi yoksa null (çizim kapak).
  static String? of({required String sport, String icon = '', String cover = ''}) {
    final name = switch (sport.trim().toLowerCase()) {
      'basketbol' => 'basketbol',
      'voleybol' => 'voleybol',
      'yuzme' => 'yuzme',
      'tenis' || 'kort-tenisi' => 'tenis',
      'masa-tenisi' => 'masa_tenisi',
      'gures' => 'gures',
      'judo' => 'judo',
      'karate' => 'karate',
      'taekwondo' => 'taekwondo',
      'cimnastik' || 'jimnastik' => 'cimnastik',
      'satranc' => 'satranc',
      'okculuk' => 'okculuk',
      'aticilik' => 'aticilik',
      'kamp' || 'genclik-kampi' => 'kamp',
      _ when cover == 'mountain' || icon == 'mountain' => 'yuruyus',
      _ when icon == 'tent' => 'kamp',
      _ => null,
    };
    return name == null ? null : '$_dir/$name.webp';
  }
}

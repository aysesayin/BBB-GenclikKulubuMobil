import '../../../core/network/api_endpoints.dart';

/// Program sayfasının ve etkinlik kartının üst görseli için branş / etkinlik türü fotoğrafları: Unsplash'ten seçildi
/// (Unsplash Lisansı, ticari kullanım serbest), uygulamaya gömülü. Fotoğrafçılar ve bağlantılar
/// `docs/GORSEL_KAYNAKLARI.md`'de. Programın kendi kapağı varsa (panelden yüklenen, `coverUrl`) o gösterilir; bu
/// fotoğraf yüklenirken yer tutar.
///
/// **Yalnız demo (mock) modunda.** Canlıda panelden girilmeyen görsel gösterilmez (ortak karar 0048): [of] null
/// döner, ekranlar kapak yokken ve yüklenirken kurum logosunu (`BrandPlaceholder`) çizer. Tek istisna: [tennisHero].
abstract final class SportPhotos {
  /// Gömülü fotoğraflar kullanılabilir mi (canlıda hayır).
  static bool get enabled => !ApiConfig.isLive;

  static const _dir = 'assets/images/sports';

  /// Tenis sayfasının giriş kartı. **Canlıda da gösterilir:** 0048'e bilinçli istisna (kullanıcı kararı, 30 Ara 2026);
  /// kart programa ya da tesise ait değil, sayfanın kendi süsüdür. Başka ekranda kullanmayın.
  static const tennisHero = '$_dir/tenis.webp';

  /// Fotoğraf yolu; eşi yoksa null (çizim kapak / renkli bant). Sıra: spor dalı (`sporDaliSlug`), etkinlik kategorisi
  /// adı ([category], ör. "Zumba / Egzersiz Etkinliği", "Şehiriçi Gezi"), son olarak kart ikonu ([icon], [cover]).
  static String? of({required String sport, String icon = '', String cover = '', String category = ''}) {
    if (!enabled) return null;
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
      _ => _byCategory(category) ?? _byIcon(icon, cover),
    };
    return name == null ? null : '$_dir/$name.webp';
  }

  /// Panelde tanımlı etkinlik kategorileri adından (büyük/küçük harf ve Türkçe İ/I farkı gözetilmez).
  static String? _byCategory(String category) {
    final c = category.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
    if (c.trim().isEmpty) return null;
    bool has(List<String> words) => words.any(c.contains);
    if (has(['kamp'])) return 'kamp';
    if (has(['yürüyüş', 'doğa', 'macera'])) return 'yuruyus';
    if (has(['oryantiring'])) return 'oryantiring';
    if (has(['zumba', 'egzersiz', 'fitness'])) return 'zumba';
    if (has(['kariyer'])) return 'kariyer';
    if (has(['teknik', 'robot', 'kodlama', 'arduino'])) return 'teknik';
    if (has(['bilim', 'teknoloji'])) return 'bilim';
    if (has(['şehiriçi', 'şehir içi', 'kent gezisi'])) return 'sehir_ici_gezi';
    if (has(['gezi', 'şehirdışı', 'şehir dışı'])) return 'sehir_disi_gezi';
    if (has(['kültür', 'sanat', 'tiyatro', 'konser', 'müzik'])) return 'kultur_sanat';
    if (has(['eğlence'])) return 'eglence';
    return null;
  }

  /// Kategori adı yokken kart ikonundan (`ContentMappers.iconFor`).
  static String? _byIcon(String icon, String cover) => switch (icon) {
    _ when cover == 'mountain' || icon == 'mountain' => 'yuruyus',
    'tent' => 'kamp',
    'briefcase' => 'kariyer',
    'chip' => 'teknik',
    'compass' => 'oryantiring',
    'bus' => 'sehir_disi_gezi',
    'sparkle' => 'bilim',
    _ => null,
  };
}

part of '../live_story_service.dart';

/// Kişinin ilgi alanları (sunucu kodları: `SPOR`, `MUZIK` …; `IlgiAlaniKatalogu`). Genel halkalarda ilgi alanına uyan
/// öğeler öne alınır, kendi aralarında ve geri kalanlar arasında halkanın sırası korunur. Seçim yoksa (misafir, uç
/// yayında değil, alan seçilmemiş) sıra değişmez.
///
/// - Fırsat: kategorisi ([_dealCategories]; sunucudaki `FirsatIlgiEslemesi` ile aynı, "Önerilen" sıralamanın eşlemesi).
/// - Etkinlik ve program: etkinlik kategori kodu ([_eventCodes], web `HizmetBolumleriSeed.EtkinlikKodlari`), spor dalı
///   ya da havuz (spor), kamp (doğa) ve kategori adındaki sözcükler ([_words]: kültür kursu, kategori kodu gelmeyen
///   etkinlik).
/// - Haber, duyuru ve kişiye özel halkalar (Sıra sende, Dersin, Kuponların) ilgi alanına bakmaz.
extension type const _Likes(Set<String> codes) {
  static const none = _Likes({});

  /// Fırsat kategorisi ilgi alanlarından birine düşüyor mu?
  bool deal(String category) => codes.any((c) => _dealCategories[c]?.contains(category) ?? false);

  /// Etkinlik ya da program (`programlar` satırı) ilgi alanlarından birine düşüyor mu?
  bool program(Map<String, dynamic> j) => codes.isNotEmpty && _programInterests(j).any(codes.contains);

  /// Uyanlar önce, sonra kalanlar; iki grubun içinde [rows]'un sırası korunur.
  List<T> first<T>(Iterable<T> rows, bool Function(T) liked) =>
      codes.isEmpty ? rows.toList() : [...rows.where(liked), ...rows.where((r) => !liked(r))];

  /// İlgi alanı → fırsat kategorileri (`FirsatIlgiEslemesi`). Gönüllülüğün fırsatta karşılığı yok.
  static const _dealCategories = <String, Set<String>>{
    'SPOR': {'SPOR', 'SAGLIK'},
    'MUZIK': {'EGLENCE'},
    'TEKNOLOJI': {'TEKNOLOJI'},
    'DOGA': {'TURIZM'},
    'SANAT': {'KITAP', 'EGLENCE'},
    'KARIYER': {'EGITIM'},
    'OYUN': {'EGLENCE', 'TEKNOLOJI'},
    'YEMEK': {'YEMEK'},
    'GEZI': {'TURIZM', 'ULASIM'},
  };

  /// Etkinlik kategori kodu (`kategoriKodu`) → ilgi alanları.
  static const _eventCodes = <String, Set<String>>{
    'SEHIR_ICI_GEZI': {'GEZI'},
    'SEHIR_DISI_GEZI': {'GEZI'},
    'ZUMBA_EGZERSIZ': {'SPOR'},
    'GENCLIK_KAMPI': {'DOGA'},
    'DOGA_YURUYUSU': {'DOGA'},
    'ORYANTIRING': {'SPOR', 'DOGA'},
    'KULTUR_SANAT': {'SANAT', 'MUZIK'},
    'DOGA_VE_MACERA': {'DOGA'},
    'TEKNIK': {'TEKNOLOJI'},
    'TEKNOLOJI_VE_BILIM': {'TEKNOLOJI'},
    'EGLENCE': {'OYUN', 'MUZIK'},
    'KARIYER_ATOLYELERI': {'KARIYER'},
    'KARIYER': {'KARIYER'},
  };

  /// Kategori adında geçen sözcük (küçük harf, Türkçe) → ilgi alanı. Yalnız kategori adına bakılır: program adı tesis
  /// adını taşır ("… Spor Tesisleri – Gitar Kursu"), yanlış eşleşirdi.
  static const _words = <(String, String)>[
    ('spor', 'SPOR'), ('yüzme', 'SPOR'), ('zumba', 'SPOR'), ('egzersiz', 'SPOR'), ('fitness', 'SPOR'),
    ('yoga', 'SPOR'), ('pilates', 'SPOR'), ('tenis', 'SPOR'),
    ('müzik', 'MUZIK'), ('gitar', 'MUZIK'), ('bağlama', 'MUZIK'), ('piyano', 'MUZIK'), ('keman', 'MUZIK'),
    ('koro', 'MUZIK'),
    ('sanat', 'SANAT'), ('resim', 'SANAT'), ('seramik', 'SANAT'), ('ebru', 'SANAT'), ('tiyatro', 'SANAT'),
    ('kültür', 'SANAT'),
    ('teknoloji', 'TEKNOLOJI'), ('bilim', 'TEKNOLOJI'), ('kodlama', 'TEKNOLOJI'), ('robotik', 'TEKNOLOJI'),
    ('yazılım', 'TEKNOLOJI'),
    ('kariyer', 'KARIYER'), ('girişim', 'KARIYER'),
    ('doğa', 'DOGA'), ('kamp', 'DOGA'), ('yürüyüş', 'DOGA'), ('macera', 'DOGA'),
    ('gezi', 'GEZI'),
    ('oyun', 'OYUN'), ('satranç', 'OYUN'), ('eğlence', 'OYUN'),
    ('yemek', 'YEMEK'), ('mutfak', 'YEMEK'), ('aşçı', 'YEMEK'), ('gastronomi', 'YEMEK'),
    ('gönüllü', 'GONULLULUK'),
  ];

  static Set<String> _programInterests(Map<String, dynamic> j) {
    final type = ContentMappers.str(j['kategoriTipi']).toUpperCase();
    final name = trLower(ContentMappers.str(j['kategoriAdi']));
    return {
      ...?_eventCodes[ContentMappers.str(j['kategoriKodu']).toUpperCase()],
      if (ContentMappers.str(j['sporDaliSlug']).isNotEmpty || type == 'SERBEST_YUZME' || type == 'TOPLU_YUZME') 'SPOR',
      if (type == 'KAMP') 'DOGA',
      for (final (word, interest) in _words)
        if (name.contains(word)) interest,
    };
  }
}

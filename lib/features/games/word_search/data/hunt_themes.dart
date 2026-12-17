import '../../../../core/utils/formatters.dart' show trUpper;

/// Kelime Avı temaları. Adları l10n'da (`gameHuntTheme…`); sıra günün teması döngüsünü belirler, değiştirmeyin.
enum HuntTheme { sport, music, science, tech, nature, bursa, kitchen, screen, career, travel }

/// Temaların kelimeleri: Türkçe ve İngilizce ayrı listeler (aynı gün aynı tema, kelimeler dile göre).
///
/// Kurallar (test/features/games/word_search/hunt_themes_test.dart denetler): temada 10–14 kelime, 3–8 harf, boşluksuz,
/// yalnız dilin ızgara harfleri; temada bir kelime ötekinin içinde (ters yazılışı dahil) geçmez, tersten de aynı
/// okunan kelime yok. Türkçe kelimeler küçük harfle yazılır, ızgarada [trUpper] ile büyür (i → İ).
abstract final class HuntThemes {
  /// Izgaranın Türkçe harfleri (Q, W, X yok).
  static const alphabetTr = [
    'A', 'B', 'C', 'Ç', 'D', 'E', 'F', 'G', 'Ğ', 'H', 'I', 'İ', 'J', 'K', 'L', //
    'M', 'N', 'O', 'Ö', 'P', 'R', 'S', 'Ş', 'T', 'U', 'Ü', 'V', 'Y', 'Z',
  ];

  /// İngilizce ızgara: A–Z.
  static const alphabetEn = [
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];

  static const _tr = <HuntTheme, List<String>>{
    HuntTheme.sport: [
      'futbol', 'voleybol', 'tenis', 'yüzme', 'koşu', 'boks', 'güreş', //
      'hentbol', 'okçuluk', 'eskrim', 'kaleci', 'hakem', 'madalya', 'şampiyon',
    ],
    HuntTheme.music: [
      'gitar', 'piyano', 'keman', 'davul', 'bağlama', 'nota', 'ritim', //
      'melodi', 'konser', 'şarkı', 'sahne', 'mikrofon', 'albüm', 'koro',
    ],
    HuntTheme.science: [
      'atom', 'hücre', 'deney', 'enerji', 'gezegen', 'molekül', 'lazer', //
      'mıknatıs', 'formül', 'fizik', 'kimya', 'biyoloji', 'teori', 'galaksi',
    ],
    HuntTheme.tech: [
      'robot', 'yazılım', 'kodlama', 'uygulama', 'internet', 'tablet', 'sunucu', //
      'şifre', 'veri', 'bulut', 'ekran', 'klavye', 'piksel', 'işlemci',
    ],
    HuntTheme.nature: [
      'orman', 'nehir', 'şelale', 'deniz', 'ağaç', 'çiçek', 'yaprak', //
      'kelebek', 'toprak', 'yağmur', 'kaya', 'vadi', 'göl', 'dağ',
    ],
    HuntTheme.bursa: [
      'uludağ', 'koza', 'iskender', 'kestane', 'şeftali', 'ipek', 'karagöz', //
      'hacivat', 'çınar', 'kaplıca', 'mudanya', 'nilüfer', 'gemlik', 'inegöl',
    ],
    HuntTheme.kitchen: [
      'tencere', 'tava', 'kaşık', 'çatal', 'bıçak', 'fırın', 'tarif', //
      'baharat', 'yumurta', 'tuz', 'şeker', 'kepçe', 'rende', 'ocak',
    ],
    HuntTheme.screen: [
      'film', 'dizi', 'oyuncu', 'yönetmen', 'senaryo', 'kamera', 'bölüm', //
      'sezon', 'fragman', 'afiş', 'bilet', 'perde', 'kurgu', 'jenerik',
    ],
    HuntTheme.career: [
      'staj', 'maaş', 'ofis', 'mülakat', 'ekip', 'proje', 'lider', //
      'hedef', 'sunum', 'girişim', 'özgeçmiş', 'terfi', 'toplantı', 'meslek',
    ],
    HuntTheme.travel: [
      'bavul', 'pasaport', 'vize', 'harita', 'kamp', 'otel', 'bilet', //
      'rota', 'pusula', 'tren', 'uçak', 'liman', 'gemi', 'rehber',
    ],
  };

  static const _en = <HuntTheme, List<String>>{
    HuntTheme.sport: [
      'SOCCER', 'TENNIS', 'BOXING', 'HOCKEY', 'RUGBY', 'GOLF', 'SKIING', //
      'ARCHERY', 'FENCING', 'REFEREE', 'MEDAL', 'CHAMPION', 'KEEPER', 'SPRINT',
    ],
    HuntTheme.music: [
      'GUITAR', 'PIANO', 'VIOLIN', 'DRUMS', 'MELODY', 'RHYTHM', 'CONCERT', //
      'SONG', 'STAGE', 'CHORUS', 'ALBUM', 'TEMPO', 'LYRICS', 'BAND',
    ],
    HuntTheme.science: [
      'ATOM', 'CELL', 'ENERGY', 'PLANET', 'MOLECULE', 'LASER', 'MAGNET', //
      'FORMULA', 'PHYSICS', 'GALAXY', 'THEORY', 'GRAVITY', 'ORBIT', 'PROTON',
    ],
    HuntTheme.tech: [
      'ROBOT', 'SOFTWARE', 'CODING', 'INTERNET', 'TABLET', 'SERVER', 'PASSWORD', //
      'DATA', 'CLOUD', 'SCREEN', 'KEYBOARD', 'PIXEL', 'CHIP', 'DRONE',
    ],
    HuntTheme.nature: [
      'FOREST', 'RIVER', 'LAKE', 'OCEAN', 'TREE', 'FLOWER', 'LEAF', //
      'MOUNTAIN', 'VALLEY', 'RAINBOW', 'STONE', 'MEADOW', 'SEED', 'BREEZE',
    ],
    HuntTheme.bursa: [
      'SILK', 'CHESTNUT', 'PEACH', 'COCOON', 'SPA', 'ULUDAG', 'ISKENDER', //
      'KARAGOZ', 'HACIVAT', 'MUDANYA', 'CABLECAR', 'BAZAAR', 'KEBAB', 'MOSQUE',
    ],
    HuntTheme.kitchen: [
      'OVEN', 'SPOON', 'FORK', 'KNIFE', 'RECIPE', 'SPICE', 'PEPPER', //
      'SALT', 'SUGAR', 'KETTLE', 'WHISK', 'BLENDER', 'PLATE', 'TOASTER',
    ],
    HuntTheme.screen: [
      'MOVIE', 'SERIES', 'ACTOR', 'DIRECTOR', 'SCRIPT', 'CAMERA', 'EPISODE', //
      'SEASON', 'TRAILER', 'POSTER', 'TICKET', 'SCREEN', 'SCENE', 'CREDITS',
    ],
    HuntTheme.career: [
      'INTERN', 'SALARY', 'OFFICE', 'RESUME', 'TEAM', 'PROJECT', 'LEADER', //
      'GOAL', 'MEETING', 'MENTOR', 'SKILL', 'STARTUP', 'CAREER', 'NETWORK',
    ],
    HuntTheme.travel: [
      'SUITCASE', 'PASSPORT', 'VISA', 'MAP', 'CAMPING', 'HOTEL', 'TICKET', //
      'ROUTE', 'COMPASS', 'TRAIN', 'PLANE', 'HARBOR', 'SHIP', 'GUIDE',
    ],
  };

  /// Desteklenen dil: `en` dışındaki her şey Türkçe.
  static String languageOf(String code) => code == 'en' ? 'en' : 'tr';

  static List<String> alphabetOf(String language) => languageOf(language) == 'en' ? alphabetEn : alphabetTr;

  /// Temanın kelimeleri, ızgaradaki gibi büyük harfle.
  static List<String> wordsOf(HuntTheme theme, String language) =>
      languageOf(language) == 'en' ? _en[theme]! : [for (final w in _tr[theme]!) trUpper(w)];
}

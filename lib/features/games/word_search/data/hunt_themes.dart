import '../../../../core/theme/locale_controller.dart';
import '../../../../core/utils/formatters.dart' show trUpper;

/// Kelime Avı temaları. Adları l10n'da (`gameHuntTheme…`; ilk 10'u `game_hunt`, sonrakiler `game_hunt_themes`
/// parçasında). Sıra günün teması döngüsünü belirler: yeni tema yalnız sona eklenir, sıra değiştirilmez.
enum HuntTheme {
  sport,
  music,
  science,
  tech,
  nature,
  bursa,
  kitchen,
  screen,
  career,
  travel,
  gaming,
  social,
  animals,
  jobs,
  transport,
  school,
  art,
  feelings,
  weather,
  space,
  produce,
  home,
  fashion,
  party,
}

/// Temaların kelime havuzları: Türkçe ve İngilizce ayrı listeler (aynı gün aynı tema, kelimeler dile göre). Her gün
/// havuzdan 7 kelime seçilir ([HuntGenerator]); tema her geldiğinde başka kelimeler çıkar.
///
/// Kurallar (test/features/games/word_search/hunt_themes_test.dart denetler): temada en az 24 kelime, 3–8 harf,
/// boşluksuz, yalnız dilin ızgara harfleri; tersten de aynı okunan kelime yok; temada bir kelime ötekinin içinde
/// (ters yazılışı dahil) geçmez (üretici günün seçiminde bunu ayrıca denetler). Türkçe kelimeler küçük harfle
/// yazılır, ızgarada [trUpper] ile büyür (i → İ).
///
/// İlk 10 temanın ilk [legacyWordCount] kelimesi 18 Aralık 2026 öncesi günlerin havuzudur: o günlerin ızgarası
/// (kayıtlı ilerleme) bunlara bağlı, sıraları değişmez. Yeni kelime listenin sonuna eklenir.
abstract final class HuntThemes {
  /// 18 Aralık 2026 öncesi günlerin tema sayısı (ilk 10 tema).
  static const legacyThemeCount = 10;

  /// 18 Aralık 2026 öncesi günlerde temanın havuzu: listenin ilk 14 kelimesi.
  static const legacyWordCount = 14;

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
      'futbol', 'voleybol', 'tenis', 'yüzme', 'koşu', 'boks', 'güreş', 'hentbol', 'okçuluk', 'eskrim', 'kaleci', //
      'hakem', 'madalya', 'şampiyon', 'basket', 'judo', 'karate', 'atletizm', 'maraton', 'kupa', 'antrenör', //
      'stadyum', 'forma', 'raket', 'smaç', 'penaltı', 'korner', 'taraftar', 'turnuva', 'rekor', 'halter', 'sörf', //
      'kano', 'yelken', 'düdük',
    ],
    HuntTheme.music: [
      'gitar', 'piyano', 'keman', 'davul', 'bağlama', 'nota', 'ritim', 'melodi', 'konser', 'şarkı', 'sahne', //
      'mikrofon', 'albüm', 'koro', 'flüt', 'saz', 'kanun', 'zurna', 'trompet', 'akordeon', 'çello', 'arp', 'tef', //
      'beste', 'nakarat', 'tempo', 'solist', 'orkestra', 'kulaklık', 'hoparlör', 'kayıt', 'klip', 'vokal', 'bando', //
      'senfoni', 'opera', 'caz', 'türkü', 'marş', 'ezgi',
    ],
    HuntTheme.science: [
      'atom', 'hücre', 'deney', 'enerji', 'gezegen', 'molekül', 'lazer', 'mıknatıs', 'formül', 'fizik', 'kimya', //
      'biyoloji', 'teori', 'galaksi', 'proton', 'nötron', 'elektron', 'kuvvet', 'ivme', 'kütle', 'yoğunluk', //
      'asit', 'baz', 'element', 'tepkime', 'evrim', 'bakteri', 'virüs', 'mikrop', 'beher', 'tüp', 'mercek', //
      'prizma', 'dalga', 'frekans', 'basınç', 'hipotez', 'gözlem', 'fosil', 'kristal', 'oksijen', 'karbon', //
      'hidrojen', 'enzim', 'protein',
    ],
    HuntTheme.tech: [
      'robot', 'yazılım', 'kodlama', 'uygulama', 'internet', 'tablet', 'sunucu', 'şifre', 'veri', 'bulut', 'ekran', //
      'klavye', 'piksel', 'işlemci', 'fare', 'modem', 'kablo', 'şarj', 'batarya', 'sensör', 'dron', 'program', //
      'sürüm', 'bellek', 'disk', 'yazıcı', 'tarayıcı', 'telefon', 'dizüstü', 'sinyal', 'anten', 'devre', 'oturum', //
      'dosya', 'klasör', 'yedek', 'imleç', 'simge', 'menü', 'pil',
    ],
    HuntTheme.nature: [
      'orman', 'nehir', 'şelale', 'deniz', 'ağaç', 'çiçek', 'yaprak', 'kelebek', 'toprak', 'yağmur', 'kaya', //
      'vadi', 'göl', 'dağ', 'tepe', 'ova', 'çayır', 'mağara', 'kum', 'taş', 'dere', 'ırmak', 'kuş', 'böcek', 'arı', //
      'mantar', 'yosun', 'sarmaşık', 'kaktüs', 'palmiye', 'çam', 'meşe', 'söğüt', 'kozalak', 'tohum', 'dal', //
      'çimen', 'çalı', 'patika', 'şafak',
    ],
    HuntTheme.bursa: [
      'uludağ', 'koza', 'iskender', 'kestane', 'şeftali', 'ipek', 'karagöz', 'hacivat', 'çınar', 'kaplıca', //
      'mudanya', 'nilüfer', 'gemlik', 'inegöl', 'cantık', 'pide', 'kebap', 'yoğurt', 'zeytin', 'havlu', 'dokuma', //
      'kumaş', 'tekstil', 'çarşı', 'bedesten', 'cami', 'türbe', 'hamam', 'kale', 'kule', 'minare', 'kubbe', 'çini', //
      'çeşme', 'kervan', 'zirve', 'dut', 'tarih',
    ],
    HuntTheme.kitchen: [
      'tencere', 'tava', 'kaşık', 'çatal', 'bıçak', 'fırın', 'tarif', 'baharat', 'yumurta', 'tuz', 'şeker', //
      'kepçe', 'rende', 'ocak', 'tabak', 'bardak', 'fincan', 'kase', 'tepsi', 'süzgeç', 'mikser', 'tezgah', //
      'önlük', 'süt', 'yağ', 'nane', 'kekik', 'tarçın', 'çorba', 'pilav', 'makarna', 'salata', 'kurabiye', 'pasta', //
      'ekmek', 'hamur', 'oklava', 'demlik', 'cezve', 'kavanoz', 'mangal', 'ızgara',
    ],
    HuntTheme.screen: [
      'film', 'dizi', 'oyuncu', 'yönetmen', 'senaryo', 'kamera', 'bölüm', 'sezon', 'fragman', 'afiş', 'bilet', //
      'perde', 'kurgu', 'jenerik', 'çekim', 'set', 'stüdyo', 'çizgi', 'komedi', 'dram', 'gerilim', 'belgesel', //
      'altyazı', 'dublaj', 'ödül', 'gala', 'koltuk', 'kahraman', 'rol', 'figüran', 'yapımcı', 'makyaj', 'efekt', //
      'final', 'tanıtım', 'seyirci', 'sinema', 'salon', 'replik',
    ],
    HuntTheme.career: [
      'staj', 'maaş', 'ofis', 'mülakat', 'ekip', 'proje', 'lider', 'hedef', 'sunum', 'girişim', 'özgeçmiş', //
      'terfi', 'toplantı', 'meslek', 'yönetici', 'çalışan', 'işveren', 'mesai', 'izin', 'rapor', 'sözleşme', //
      'imza', 'bütçe', 'müşteri', 'şirket', 'ajanda', 'takvim', 'yetenek', 'beceri', 'eğitim', 'kurs', 'mentor', //
      'deneyim', 'başvuru', 'ilan', 'teklif', 'pozisyon', 'unvan', 'prim', 'kariyer', 'vizyon', 'sektör', 'fikir',
    ],
    HuntTheme.travel: [
      'bavul', 'pasaport', 'vize', 'harita', 'kamp', 'otel', 'bilet', 'rota', 'pusula', 'tren', 'uçak', 'liman', //
      'gemi', 'rehber', 'tatil', 'valiz', 'turist', 'müze', 'plaj', 'kumsal', 'çadır', 'hostel', 'pansiyon', //
      'gümrük', 'terminal', 'kabin', 'hatıra', 'manzara', 'gezi', 'gezgin', 'macera', 'yolcu', 'bagaj', 'döviz', //
      'kıyı', 'otostop', 'uçuş', 'aktarma',
    ],
    HuntTheme.gaming: [
      'seviye', 'karakter', 'görev', 'skor', 'puan', 'konsol', 'kumanda', 'avatar', 'kalkan', 'kılıç', 'iksir', //
      'hazine', 'canavar', 'ejderha', 'zindan', 'strateji', 'takım', 'lonca', 'ganimet', 'sandık', 'rozet', //
      'bulmaca', 'zar', 'piyon', 'satranç', 'kart', 'deste', 'joker', 'hamle', 'zafer', 'yenilgi', 'rakip', //
      'ipucu', 'tuzak', 'büyü', 'portal',
    ],
    HuntTheme.social: [
      'takip', 'beğeni', 'yorum', 'paylaşım', 'hikaye', 'profil', 'gönderi', 'mesaj', 'etiket', 'filtre', 'video', //
      'canlı', 'yayın', 'abone', 'kanal', 'akış', 'trend', 'emoji', 'özçekim', 'bildirim', 'sohbet', 'grup', //
      'bağlantı', 'fenomen', 'içerik', 'viral', 'kaydır', 'fotoğraf', 'logo', 'reklam', 'hesap', 'engel', //
      'arkadaş', 'davet', 'anket',
    ],
    HuntTheme.animals: [
      'aslan', 'kaplan', 'fil', 'zürafa', 'zebra', 'maymun', 'ayı', 'kurt', 'tilki', 'tavşan', 'sincap', 'kirpi', //
      'kartal', 'baykuş', 'penguen', 'yunus', 'balina', 'köpek', 'kedi', 'inek', 'koyun', 'keçi', 'tavuk', 'ördek', //
      'kaz', 'papağan', 'timsah', 'yılan', 'kurbağa', 'karınca', 'ceylan', 'geyik', 'leopar', 'panda', 'koala', //
      'kanguru', 'ahtapot', 'fok',
    ],
    HuntTheme.jobs: [
      'doktor', 'öğretmen', 'mühendis', 'avukat', 'hemşire', 'polis', 'aşçı', 'pilot', 'şoför', 'çiftçi', 'berber', //
      'terzi', 'fırıncı', 'kasap', 'eczacı', 'mimar', 'yazar', 'ressam', 'garson', 'kaptan', 'hakim', 'savcı', //
      'dişçi', 'bekçi', 'tamirci', 'marangoz', 'bahçıvan', 'gazeteci', 'sporcu', 'şarkıcı', 'dansçı', 'balıkçı', //
      'çoban', 'kuaför', 'memur', 'asker', 'kasiyer', 'boyacı', 'postacı', 'psikolog',
    ],
    HuntTheme.transport: [
      'otobüs', 'metro', 'tramvay', 'taksi', 'bisiklet', 'vapur', 'feribot', 'minibüs', 'dolmuş', 'kamyon', //
      'motor', 'kaykay', 'durak', 'peron', 'istasyon', 'otoyol', 'köprü', 'tünel', 'trafik', 'kavşak', 'rampa', //
      'şerit', 'kask', 'tekerlek', 'yakıt', 'benzin', 'hız', 'araba', 'sürücü', 'fren', 'korna', 'plaka', //
      'ehliyet', 'kaldırım', 'yaya', 'otopark', 'garaj',
    ],
    HuntTheme.school: [
      'kalem', 'defter', 'silgi', 'cetvel', 'sıra', 'tahta', 'sınav', 'ödev', 'karne', 'teneffüs', 'zil', 'kantin', //
      'müdür', 'öğrenci', 'sınıf', 'ders', 'kitap', 'çanta', 'tebeşir', 'pergel', 'atlas', 'servis', 'yoklama', //
      'koridor', 'diploma', 'kampüs', 'hoca', 'okul', 'kulüp', 'sözlü', 'yazılı', 'dönem', 'coğrafya', 'resim', //
      'beden', 'not',
    ],
    HuntTheme.art: [
      'fırça', 'tuval', 'boya', 'palet', 'heykel', 'çizim', 'eskiz', 'sergi', 'galeri', 'portre', 'kolaj', //
      'seramik', 'mozaik', 'gravür', 'grafiti', 'kil', 'renk', 'ton', 'gölge', 'kırmızı', 'mavi', 'yeşil', 'sarı', //
      'turuncu', 'mor', 'pembe', 'beyaz', 'siyah', 'gri', 'lacivert', 'turkuaz', 'bordo', 'eflatun', 'lila', 'bej', //
      'krem', 'gümüş', 'altın', 'haki', 'fuşya', 'mercan', 'leylak', 'hardal',
    ],
    HuntTheme.feelings: [
      'mutlu', 'üzgün', 'kızgın', 'heyecan', 'sevgi', 'korku', 'merak', 'umut', 'huzur', 'öfke', 'neşe', 'şaşkın', //
      'gurur', 'utanç', 'özlem', 'sabır', 'cesaret', 'endişe', 'sevinç', 'hayret', 'keyif', 'coşku', 'hüzün', //
      'kaygı', 'güven', 'şefkat', 'empati', 'minnet', 'kıskanç', 'sakin', 'yorgun', 'stres', 'rahat', 'pişman', //
      'yalnız', 'mahcup', 'tutku', 'kahkaha', 'gözyaşı', 'sıkıntı', 'merhamet', 'saygı', 'dostluk',
    ],
    HuntTheme.weather: [
      'ilkbahar', 'yaz', 'sonbahar', 'kış', 'kar', 'güneş', 'bulut', 'rüzgar', 'fırtına', 'şimşek', 'dolu', //
      'kırağı', 'buz', 'sağanak', 'nem', 'sıcak', 'soğuk', 'serin', 'ılık', 'tipi', 'poyraz', 'lodos', 'meltem', //
      'kasırga', 'hortum', 'yıldırım', 'don', 'mevsim', 'iklim', 'derece', 'şemsiye', 'sel',
    ],
    HuntTheme.space: [
      'roket', 'yıldız', 'meteor', 'astronot', 'uydu', 'mekik', 'teleskop', 'nebula', 'kuasar', 'yörünge', //
      'atmosfer', 'kozmos', 'evren', 'krater', 'kapsül', 'uzaylı', 'asteroit', 'karanlık', 'tutulma', 'dolunay', //
      'hilal', 'göktaşı', 'gökada', 'pulsar', 'kuyruk', 'sonda', 'modül', 'fırlatma', 'boşluk', 'burç', 'kutup', //
      'ufuk',
    ],
    HuntTheme.produce: [
      'elma', 'armut', 'kiraz', 'çilek', 'muz', 'karpuz', 'kavun', 'üzüm', 'erik', 'incir', 'nar', 'ayva', //
      'portakal', 'mandalin', 'limon', 'ananas', 'kivi', 'vişne', 'havuç', 'domates', 'biber', 'patlıcan', //
      'ıspanak', 'soğan', 'sarımsak', 'lahana', 'marul', 'pırasa', 'bezelye', 'fasulye', 'turp', 'mısır', //
      'brokoli', 'kayısı', 'greyfurt', 'maydanoz', 'hurma', 'avokado', 'mercimek', 'nohut', 'patates',
    ],
    HuntTheme.home: [
      'kanepe', 'masa', 'sandalye', 'yatak', 'dolap', 'halı', 'lamba', 'ayna', 'raf', 'kapı', 'pencere', 'balkon', //
      'mutfak', 'banyo', 'yastık', 'yorgan', 'sehpa', 'avize', 'priz', 'musluk', 'merdiven', 'çatı', 'bahçe', //
      'duvar', 'kilit', 'anahtar', 'paspas', 'kitaplık', 'çekmece', 'şömine', 'tavan', 'zemin', 'oda', 'süpürge', //
      'çamaşır', 'vazo', 'saksı', 'kilim', 'minder', 'komodin', 'gardırop', 'mobilya', 'bodrum',
    ],
    HuntTheme.fashion: [
      'tişört', 'ceket', 'mont', 'pantolon', 'etek', 'elbise', 'şapka', 'atkı', 'eldiven', 'çorap', 'ayakkabı', //
      'bot', 'terlik', 'kemer', 'gömlek', 'yelek', 'şort', 'eşofman', 'hırka', 'kaban', 'bere', 'cüzdan', 'gözlük', //
      'saat', 'kolye', 'yüzük', 'küpe', 'bileklik', 'kot', 'askı', 'düğme', 'fermuar', 'cep', 'yaka', 'pijama', //
      'mayo', 'sandalet', 'butik', 'vitrin', 'desen', 'stil', 'kombin', 'aksesuar', 'şal', 'kravat', 'fular',
    ],
    HuntTheme.party: [
      'balon', 'hediye', 'parti', 'dans', 'kostüm', 'maske', 'fişek', 'konfeti', 'şenlik', 'bayram', 'düğün', //
      'kutlama', 'tören', 'alkış', 'fener', 'kortej', 'geçit', 'stant', 'yarışma', 'karnaval', 'festival', //
      'eğlence', 'süsleme', 'kurdele', 'paket', 'sürpriz', 'yılbaşı', 'tebrik', 'piknik', 'gösteri', 'kermes', //
      'panayır', 'lunapark', 'misafir', 'ikram', 'nişan',
    ],
  };

  static const _en = <HuntTheme, List<String>>{
    HuntTheme.sport: [
      'SOCCER', 'TENNIS', 'BOXING', 'HOCKEY', 'RUGBY', 'GOLF', 'SKIING', 'ARCHERY', 'FENCING', 'REFEREE', 'MEDAL', //
      'CHAMPION', 'KEEPER', 'SPRINT', 'BASEBALL', 'CRICKET', 'CYCLING', 'ROWING', 'SURFING', 'JUDO', 'KARATE', //
      'MARATHON', 'TROPHY', 'STADIUM', 'JERSEY', 'RACKET', 'PENALTY', 'CORNER', 'COACH', 'LEAGUE', 'WHISTLE', //
      'SAILING', 'DIVING', 'ATHLETE',
    ],
    HuntTheme.music: [
      'GUITAR', 'PIANO', 'VIOLIN', 'DRUMS', 'MELODY', 'RHYTHM', 'CONCERT', 'SONG', 'STAGE', 'CHORUS', 'ALBUM', //
      'TEMPO', 'LYRICS', 'BAND', 'FLUTE', 'CELLO', 'TRUMPET', 'HARP', 'BANJO', 'UKULELE', 'ORGAN', 'CHORD', 'NOTE', //
      'BEAT', 'REMIX', 'SINGER', 'RAPPER', 'VOCALS', 'HEADSET', 'SPEAKER', 'PLAYLIST', 'OPERA', 'ANTHEM', 'BALLAD', //
      'ENCORE', 'STUDIO', 'TUNE', 'SYMPHONY',
    ],
    HuntTheme.science: [
      'ATOM', 'CELL', 'ENERGY', 'PLANET', 'MOLECULE', 'LASER', 'MAGNET', 'FORMULA', 'PHYSICS', 'GALAXY', 'THEORY', //
      'GRAVITY', 'ORBIT', 'PROTON', 'NEUTRON', 'ELECTRON', 'FORCE', 'MASS', 'DENSITY', 'ACID', 'ELEMENT', //
      'REACTION', 'GENE', 'BACTERIA', 'VIRUS', 'MICROBE', 'BEAKER', 'LENS', 'PRISM', 'WAVE', 'FOSSIL', 'CRYSTAL', //
      'OXYGEN', 'CARBON', 'HYDROGEN', 'ENZYME', 'PROTEIN', 'BIOLOGY', 'CHEMIST', 'LAB',
    ],
    HuntTheme.tech: [
      'ROBOT', 'SOFTWARE', 'CODING', 'INTERNET', 'TABLET', 'SERVER', 'PASSWORD', 'DATA', 'CLOUD', 'SCREEN', //
      'KEYBOARD', 'PIXEL', 'CHIP', 'DRONE', 'MOUSE', 'MODEM', 'CABLE', 'CHARGER', 'BATTERY', 'SENSOR', 'PROGRAM', //
      'UPDATE', 'MEMORY', 'DISK', 'PRINTER', 'BROWSER', 'PHONE', 'LAPTOP', 'SIGNAL', 'ANTENNA', 'CIRCUIT', 'LOGIN', //
      'FILE', 'FOLDER', 'BACKUP', 'CURSOR', 'ICON', 'MENU', 'WIFI', 'APP',
    ],
    HuntTheme.nature: [
      'FOREST', 'RIVER', 'LAKE', 'OCEAN', 'TREE', 'FLOWER', 'LEAF', 'MOUNTAIN', 'VALLEY', 'RAINBOW', 'STONE', //
      'MEADOW', 'SEED', 'BREEZE', 'HILL', 'CAVE', 'SAND', 'ROCK', 'CREEK', 'BIRD', 'INSECT', 'BEE', 'MUSHROOM', //
      'MOSS', 'IVY', 'CACTUS', 'PALM', 'PINE', 'OAK', 'WILLOW', 'ACORN', 'ROOT', 'BRANCH', 'GRASS', 'BUSH', //
      'TRAIL', 'CANYON', 'ISLAND', 'CLIFF', 'DESERT', 'SWAMP',
    ],
    HuntTheme.bursa: [
      'SILK', 'CHESTNUT', 'PEACH', 'COCOON', 'SPA', 'ULUDAG', 'ISKENDER', 'KARAGOZ', 'HACIVAT', 'MUDANYA', //
      'CABLECAR', 'BAZAAR', 'KEBAB', 'MOSQUE', 'YOGURT', 'OLIVE', 'TOWEL', 'FABRIC', 'TEXTILE', 'MARKET', 'DOME', //
      'MINARET', 'FOUNTAIN', 'CARAVAN', 'SUMMIT', 'SNOW', 'SKI', 'HISTORY', 'CASTLE', 'TOWER', 'TOMB', 'HAMMAM', //
      'PUPPET', 'SHADOW', 'BUTTER', 'MULBERRY', 'WEAVING', 'LOOM', 'THERMAL',
    ],
    HuntTheme.kitchen: [
      'OVEN', 'SPOON', 'FORK', 'KNIFE', 'RECIPE', 'SPICE', 'PEPPER', 'SALT', 'SUGAR', 'KETTLE', 'WHISK', 'BLENDER', //
      'PLATE', 'TOASTER', 'BOWL', 'CUP', 'MUG', 'POT', 'TRAY', 'LADLE', 'GRATER', 'APRON', 'FLOUR', 'MILK', 'MINT', //
      'THYME', 'CINNAMON', 'SOUP', 'RICE', 'PASTA', 'SALAD', 'COOKIE', 'BREAD', 'DOUGH', 'NAPKIN', 'FRIDGE', //
      'SINK', 'STOVE', 'GRILL', 'JAR',
    ],
    HuntTheme.screen: [
      'MOVIE', 'SERIES', 'ACTOR', 'DIRECTOR', 'SCRIPT', 'CAMERA', 'EPISODE', 'SEASON', 'TRAILER', 'POSTER', //
      'TICKET', 'SCREEN', 'SCENE', 'CREDITS', 'STUDIO', 'CARTOON', 'COMEDY', 'DRAMA', 'THRILLER', 'HORROR', //
      'SUBTITLE', 'DUBBING', 'AWARD', 'PREMIERE', 'POPCORN', 'HERO', 'VILLAIN', 'ROLE', 'EXTRA', 'PRODUCER', //
      'COSTUME', 'MAKEUP', 'EFFECTS', 'FINALE', 'CINEMA', 'AUDIENCE', 'SEQUEL', 'PLOT', 'CAST', 'ANIME', 'SITCOM',
    ],
    HuntTheme.career: [
      'INTERN', 'SALARY', 'OFFICE', 'RESUME', 'TEAM', 'PROJECT', 'LEADER', 'GOAL', 'MEETING', 'MENTOR', 'SKILL', //
      'STARTUP', 'CAREER', 'NETWORK', 'MANAGER', 'EMPLOYER', 'BOSS', 'SHIFT', 'REPORT', 'CONTRACT', 'BUDGET', //
      'CLIENT', 'COMPANY', 'AGENDA', 'CALENDAR', 'TALENT', 'TRAINING', 'COURSE', 'JOB', 'OFFER', 'BONUS', 'TITLE', //
      'VISION', 'IDEA', 'DEADLINE', 'PITCH', 'TASK', 'HIRE',
    ],
    HuntTheme.travel: [
      'SUITCASE', 'PASSPORT', 'VISA', 'MAP', 'CAMPING', 'HOTEL', 'TICKET', 'ROUTE', 'COMPASS', 'TRAIN', 'PLANE', //
      'HARBOR', 'SHIP', 'GUIDE', 'HOLIDAY', 'TOURIST', 'MUSEUM', 'BEACH', 'TENT', 'HOSTEL', 'CUSTOMS', 'AIRPORT', //
      'CABIN', 'LUGGAGE', 'BACKPACK', 'SOUVENIR', 'POSTCARD', 'VIEW', 'TRIP', 'JOURNEY', 'VOYAGE', 'CRUISE', //
      'COAST', 'FERRY', 'BOOKING', 'GATE', 'FLIGHT', 'CURRENCY', 'RESORT',
    ],
    HuntTheme.gaming: [
      'QUEST', 'SCORE', 'POINTS', 'CONSOLE', 'GAMEPAD', 'AVATAR', 'SHIELD', 'SWORD', 'POTION', 'TREASURE', //
      'MONSTER', 'DRAGON', 'DUNGEON', 'STRATEGY', 'GUILD', 'LOOT', 'CHEST', 'BADGE', 'PUZZLE', 'DICE', 'PAWN', //
      'CHESS', 'CARD', 'DECK', 'JOKER', 'VICTORY', 'RIVAL', 'HINT', 'TRAP', 'SPELL', 'PORTAL', 'PLAYER', 'ARCADE', //
      'COMBO', 'MISSION',
    ],
    HuntTheme.social: [
      'FOLLOW', 'LIKE', 'COMMENT', 'SHARE', 'STORY', 'PROFILE', 'POST', 'MESSAGE', 'HASHTAG', 'FILTER', 'VIDEO', //
      'LIVE', 'STREAM', 'CHANNEL', 'FEED', 'TREND', 'EMOJI', 'SELFIE', 'ALERT', 'CHAT', 'GROUP', 'LINK', 'CONTENT', //
      'VIRAL', 'SCROLL', 'PHOTO', 'LOGO', 'ADVERT', 'ACCOUNT', 'BLOCK', 'FRIEND', 'INVITE', 'POLL', 'REPLY', //
      'MEME', 'REEL', 'BIO',
    ],
    HuntTheme.animals: [
      'LION', 'TIGER', 'ELEPHANT', 'GIRAFFE', 'ZEBRA', 'MONKEY', 'BEAR', 'WOLF', 'FOX', 'RABBIT', 'SQUIRREL', //
      'HEDGEHOG', 'EAGLE', 'OWL', 'PENGUIN', 'DOLPHIN', 'WHALE', 'DOG', 'CAT', 'COW', 'SHEEP', 'GOAT', 'CHICKEN', //
      'DUCK', 'GOOSE', 'PARROT', 'SNAKE', 'FROG', 'BEE', 'DEER', 'LEOPARD', 'PANDA', 'KOALA', 'KANGAROO', //
      'OCTOPUS', 'SEAL', 'HORSE', 'CAMEL', 'SHARK',
    ],
    HuntTheme.jobs: [
      'DOCTOR', 'TEACHER', 'ENGINEER', 'LAWYER', 'NURSE', 'OFFICER', 'CHEF', 'PILOT', 'DRIVER', 'FARMER', 'BARBER', //
      'TAILOR', 'BAKER', 'BUTCHER', 'WRITER', 'PAINTER', 'WAITER', 'CAPTAIN', 'JUDGE', 'DENTIST', 'GUARD', //
      'MECHANIC', 'GARDENER', 'REPORTER', 'DANCER', 'FISHER', 'SHEPHERD', 'CLERK', 'SOLDIER', 'CASHIER', 'COURIER', //
      'PLUMBER', 'VET', 'SURGEON', 'EDITOR', 'DESIGNER', 'MINER', 'SAILOR', 'BANKER',
    ],
    HuntTheme.transport: [
      'BUS', 'METRO', 'TRAM', 'TAXI', 'BICYCLE', 'TRUCK', 'SCOOTER', 'PLATFORM', 'STATION', 'HIGHWAY', 'BRIDGE', //
      'TUNNEL', 'TRAFFIC', 'JUNCTION', 'RAMP', 'LANE', 'HELMET', 'WHEEL', 'FUEL', 'GASOLINE', 'SPEED', 'CAR', //
      'BRAKE', 'HORN', 'LICENSE', 'SIDEWALK', 'PARKING', 'GARAGE', 'ROAD', 'TIRE', 'ENGINE', 'VAN',
    ],
    HuntTheme.school: [
      'PENCIL', 'NOTEBOOK', 'ERASER', 'RULER', 'DESK', 'BOARD', 'EXAM', 'HOMEWORK', 'BREAK', 'BELL', 'CANTEEN', //
      'STUDENT', 'CLASS', 'LESSON', 'CHALK', 'ATLAS', 'UNIFORM', 'HALLWAY', 'DIPLOMA', 'CAMPUS', 'CLUB', 'QUIZ', //
      'GRADE', 'TERM', 'MATH', 'LOCKER', 'LIBRARY', 'GLUE', 'SCISSORS', 'MARKER', 'ESSAY', 'SCIENCE', 'RECESS', //
      'TUTOR',
    ],
    HuntTheme.art: [
      'BRUSH', 'CANVAS', 'PAINT', 'PALETTE', 'STATUE', 'DRAWING', 'SKETCH', 'EXHIBIT', 'GALLERY', 'PORTRAIT', //
      'COLLAGE', 'CERAMIC', 'MOSAIC', 'GRAFFITI', 'CLAY', 'DESIGN', 'COLOR', 'SHADE', 'TONE', 'RED', 'BLUE', //
      'GREEN', 'YELLOW', 'ORANGE', 'PURPLE', 'PINK', 'WHITE', 'BLACK', 'GRAY', 'NAVY', 'TEAL', 'MAROON', 'LILAC', //
      'BEIGE', 'CREAM', 'SILVER', 'GOLD', 'KHAKI', 'CORAL', 'MAGENTA', 'VIOLET', 'INDIGO', 'CRAYON', 'EASEL',
    ],
    HuntTheme.feelings: [
      'HAPPY', 'SAD', 'ANGRY', 'EXCITED', 'LOVE', 'FEAR', 'CURIOUS', 'HOPE', 'CALM', 'JOY', 'SURPRISE', 'PRIDE', //
      'SHAME', 'LONGING', 'PATIENCE', 'COURAGE', 'WORRY', 'DELIGHT', 'WONDER', 'BLISS', 'PASSION', 'ANXIETY', //
      'TRUST', 'KINDNESS', 'EMPATHY', 'GRATEFUL', 'JEALOUS', 'RELAXED', 'TIRED', 'STRESS', 'LONELY', 'REGRET', //
      'SHY', 'LAUGHTER', 'TEARS', 'BORED', 'CHEERFUL', 'NERVOUS', 'PEACE', 'RESPECT',
    ],
    HuntTheme.weather: [
      'SPRING', 'SUMMER', 'AUTUMN', 'WINTER', 'SNOW', 'RAIN', 'SUN', 'CLOUD', 'WIND', 'STORM', 'THUNDER', 'FOG', //
      'HAIL', 'FROST', 'ICE', 'DEW', 'SHOWER', 'HUMID', 'WARM', 'COLD', 'COOL', 'HEAT', 'TORNADO', 'BLIZZARD', //
      'DROUGHT', 'FLOOD', 'CLIMATE', 'DEGREE', 'UMBRELLA', 'MONSOON', 'DRIZZLE', 'SLEET', 'MIST', 'GALE', //
      'FORECAST', 'THAW',
    ],
    HuntTheme.space: [
      'ROCKET', 'STAR', 'METEOR', 'MOON', 'SHUTTLE', 'NEBULA', 'QUASAR', 'COSMOS', 'UNIVERSE', 'CRATER', 'CAPSULE', //
      'ALIEN', 'ASTEROID', 'ECLIPSE', 'COMET', 'PULSAR', 'PROBE', 'MODULE', 'LAUNCH', 'VOID', 'ZODIAC', 'LUNAR', //
      'SOLAR', 'ROVER', 'CREW', 'HORIZON', 'POLE', 'ZENITH', 'NOVA', 'AIRLOCK', 'CRESCENT', 'EQUINOX', 'SPACE',
    ],
    HuntTheme.produce: [
      'APPLE', 'PEAR', 'CHERRY', 'BANANA', 'MELON', 'GRAPE', 'PLUM', 'FIG', 'QUINCE', 'LEMON', 'LIME', 'KIWI', //
      'CARROT', 'TOMATO', 'EGGPLANT', 'SPINACH', 'ONION', 'GARLIC', 'CABBAGE', 'LETTUCE', 'LEEK', 'PEAS', 'BEANS', //
      'RADISH', 'CORN', 'BROCCOLI', 'APRICOT', 'PARSLEY', 'CUCUMBER', 'DATE', 'AVOCADO', 'LENTIL', 'POTATO', //
      'MANGO', 'PAPAYA', 'CELERY', 'PUMPKIN', 'BERRY',
    ],
    HuntTheme.home: [
      'SOFA', 'TABLE', 'CHAIR', 'BED', 'CLOSET', 'CURTAIN', 'RUG', 'LAMP', 'MIRROR', 'SHELF', 'DOOR', 'WINDOW', //
      'BALCONY', 'KITCHEN', 'BATHROOM', 'PILLOW', 'BLANKET', 'DRAWER', 'CARPET', 'FAUCET', 'STAIRS', 'ROOF', //
      'GARDEN', 'WALL', 'LOCK', 'KEY', 'CEILING', 'FLOOR', 'VACUUM', 'LAUNDRY', 'VASE', 'CUSHION', 'DRESSER', //
      'WARDROBE', 'BASEMENT', 'ATTIC', 'BROOM', 'SOCKET', 'HEATER',
    ],
    HuntTheme.fashion: [
      'SHIRT', 'SWEATER', 'JACKET', 'COAT', 'PANTS', 'JEANS', 'SKIRT', 'DRESS', 'HAT', 'SCARF', 'GLOVES', 'SOCKS', //
      'SHOES', 'BOOTS', 'SLIPPERS', 'BELT', 'VEST', 'SHORTS', 'HOODIE', 'CAP', 'BERET', 'WALLET', 'GLASSES', //
      'WATCH', 'NECKLACE', 'EARRING', 'BRACELET', 'BUTTON', 'ZIPPER', 'POCKET', 'COLLAR', 'PAJAMAS', 'SWIMSUIT', //
      'SANDALS', 'BOUTIQUE', 'OUTFIT', 'PATTERN', 'STYLE', 'SHAWL', 'TIE',
    ],
    HuntTheme.party: [
      'BALLOON', 'GIFT', 'PARTY', 'DANCE', 'MASK', 'FIREWORK', 'CONFETTI', 'PARADE', 'WEDDING', 'CEREMONY', //
      'APPLAUSE', 'LANTERN', 'CARNIVAL', 'FESTIVAL', 'FUN', 'RIBBON', 'PRESENT', 'CAKE', 'CANDLE', 'GUEST', //
      'PICNIC', 'SHOW', 'FAIR', 'BANNER', 'DISCO', 'PROM', 'GALA', 'CHEER', 'BIRTHDAY', 'FEAST', 'KARAOKE', //
      'CROWD',
    ],
  };

  /// Kelime havuzunun dili: Türkçe dışındaki her dilde İngilizce.
  static String languageOf(String code) => LocaleController.trOrEn(code);

  static List<String> alphabetOf(String language) => languageOf(language) == 'en' ? alphabetEn : alphabetTr;

  /// Temanın kelime havuzu, ızgaradaki gibi büyük harfle.
  static List<String> wordsOf(HuntTheme theme, String language) =>
      languageOf(language) == 'en' ? _en[theme]! : [for (final w in _tr[theme]!) trUpper(w)];
}

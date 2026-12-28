import 'dart:math' as math;

import '../../../../core/theme/locale_controller.dart';

/// Dörtlü Bul grubu: başlık (tr/en) ve gruba uyan kelimeler. Bulmaca her gruptan 4 kelime alır.
class GroupCategory {
  const GroupCategory({
    required this.id,
    required this.level,
    required this.titleTr,
    required this.titleEn,
    required this.members,
    this.lookalikes = const [],
  });

  final String id;

  /// Zorluk: 0 kolay (sarı) … 3 en zor (pembe). Günün bulmacası her zorluktan bir grup alır; aynı zorluktaki iki grup
  /// aynı gün hiç çıkmaz. Birbirine karışabilecek gruplar (ör. camiler ile UNESCO alanları) bu yüzden aynı zorluktadır.
  final int level;
  final String titleTr;
  final String titleEn;

  /// Gruba uyan kelimeler. Başka zorluktaki bir gruba da gerçekten uyan kelime iki listede de yazılır: o iki grup aynı
  /// gün çıkarsa kelime hiçbirinde kullanılmaz (bulmacada tek doğru cevap olsun).
  final List<String> members;

  /// Bu gruba üye olmayan ama uyar sanılabilecek, başka zorluktaki gruplarda yazılı kelimeler (ör. “Önüne Kara gelir”
  /// için ağaçlardaki “Çam”: Karaçam). Bu grup tahtadaysa o kelimeler kendi gruplarında da kullanılmaz.
  final List<String> lookalikes;

  String title(String locale) => LocaleController.trOrEn(locale) == 'en' ? titleEn : titleTr;
}

/// Günün bulmacasındaki bir grup: grup ve seçilen 4 kelime.
class PuzzleGroup {
  const PuzzleGroup(this.category, this.words);

  final GroupCategory category;
  final List<String> words;
}

/// Günün bulmacası: zorluk sırasıyla 4 grup ve 16 kelimenin karışık dizilişi.
class GroupPuzzle {
  const GroupPuzzle({required this.groups, required this.board});

  final List<PuzzleGroup> groups;
  final List<String> board;

  /// Kelimenin grubu (0-3); bulmacada yoksa -1.
  int groupOf(String word) => groups.indexWhere((g) => g.words.contains(word));
}

/// Dörtlü Bul kelime bankası: Bursa'dan doğrulanmış bilgiler (ilçeler, UNESCO "Bursa ve Cumalıkızık" bileşenleri,
/// teleferik istasyonları …) ve gençlerin genel kültürü (gezegenler, müzik, yazılım, mutfak …), her zorlukta en az 16
/// grup. Kelime en çok iki sözcük olsun ve her satırı ~11 harfi geçmesin: karo dar (4 sütun), ekran çok sözcüklüyü
/// iki satıra böler ve sığmayanı küçültür. Kelimeler Türkçe; İngilizcede de Türkçe görünür (Bursa adları gibi).
///
/// Farklı zorluktaki gruplar aynı gün çıkabildiği için birine uyan kelime ötekine de uymamalı. Aynı konudakiler aynı
/// zorlukta (hiç birlikte çıkmaz): İtalyan mutfağı, hamur işleri, tatlılar, kahve; programlama, kod terimleri,
/// matematik; Bursa'nın ve Türkiye'nin gölleri; satranç ve iskambil; telli ve üflemeli çalgılar; çiçekler ve ağaçlar.
/// Bilerek yapılanlar:
/// - Padişahlar ilçelerle aynı zorlukta: "Osman Gazi", "Orhan Gazi" Osmangazi / Orhangazi ilçesi sanılabilir.
/// - İznik ilçelerde yok: UNESCO Geçici Listesi'nde, aday; UNESCO grubuna uyar sanılabilir.
/// - Eski Kaplıca hem kaplıcalarda hem UNESCO'da: Hüdavendigar Külliyesi'nin hamamı olarak Dünya Mirası alanında.
/// - Su grubunun 4 kelimesi hep birlikte çıkar; "Nilüfer Çayı" tahtadayken "Nilüfer" ilçe olarak tek anlamlıdır.
/// - "şekeri" grubunda Kestane yok (Bursa lezzeti sanılır); Karagöz'de Çelebi yok (Çelebi Mehmed sanılır); lezzetlerde
///   Mihaliç peyniri yok (Mihaliç, Karacabey'in eski adı olarak eski adlar grubunda).
/// - Çiçeklerde Nilüfer, Karanfil yok (ilçe; baharat); baharatlarda Nane yok ("Nane şekeri"); başkentlerde Tokyo, para
///   birimlerinde Yen yok (Japoncadan gelen sözcükler); kahvede "Filtre" tek başına yok (mutfakta süzgeç sanılır).
/// - İki listede birden: Koza (ipekçilik / Altın Koza), Kaval (çalgı / kaval kemiği), Mars (gezegen / tavlada mars),
///   Ağrı (dağ / il ve acı), Çam (ağaç / Yeşilçam), Nikaia (İznik / eski adlar); Kayak, Ege, Pop, Kavak, Sis tersten de
///   aynı okunur.
/// - Köylerde Tirilye ve Misi bugün de kullanılan ama eski adlar (Zeytinbağı, Gümüştepe): eski adlarla birlikte çıkmaz.
///
/// Kaynaklar: Kültür Portalı / bursa.com.tr (İznik surları: İstanbul, Lefke, Yenişehir, Göl kapıları; Göl Kapısı
/// yıkık), Tofaş Bursa Anadolu Arabaları Müzesi (2002), Mudanya Mütareke Evi Müzesi, Uluumay Müzesi; Bursa tarihi
/// köyleri (Gölyazı, Misi, Tirilye, Saitabat, Kumyaka/Sige); Cilimboz ve Deliçay dereleri; Bursaspor 2009-10 Süper
/// Lig şampiyonu (teknik direktör Ertuğrul Sağlam); tavla zar adları (hep yek, dubara, düşeş, şeş beş); TDK toygar,
/// turgay (tarla kuşu), sungur, tuğrul (avcı kuşlar).
abstract final class GroupBank {
  static const groupSize = 4;
  static const groupCount = 4;

  /// Bir grup son bu kadar günde çıktıysa yeniden seçilmez (zorluğunda dinlenmiş grup kalmadıysa en uzun süredir
  /// çıkmayan alınır). Her zorlukta bundan çok grup olmalı.
  static const cooldownDays = 14;

  static const categories = <GroupCategory>[
    // Kolay
    GroupCategory(
      id: 'ilceler',
      level: 0,
      titleTr: 'Bursa ilçeleri',
      titleEn: 'Districts of Bursa',
      members: ['Nilüfer', 'Gemlik', 'İnegöl', 'Mudanya', 'Kestel', 'Gürsu', 'Karacabey', 'Yenişehir', 'Keles', 'Orhaneli', 'Harmancık', 'Büyükorhan'],
    ),
    GroupCategory(
      id: 'lezzetler',
      level: 0,
      titleTr: 'Bursa lezzetleri',
      titleEn: 'Tastes of Bursa',
      members: ['İskender', 'Pideli köfte', 'İnegöl köfte', 'Cantık', 'Kestane şekeri', 'Tahinli pide', 'Kemalpaşa tatlısı'],
    ),
    GroupCategory(
      id: 'kis',
      level: 0,
      titleTr: 'Uludağ’da kış eğlencesi',
      titleEn: 'Winter fun on Uludağ',
      members: ['Kayak', 'Snowboard', 'Kızak', 'Kardan adam', 'Kartopu'],
    ),
    GroupCategory(
      id: 'padisahlar',
      level: 0,
      titleTr: 'Bursa’da yatan Osmanlı padişahları',
      titleEn: 'Ottoman sultans buried in Bursa',
      members: ['Osman Gazi', 'Orhan Gazi', 'I. Murad', 'Yıldırım Bayezid', 'Çelebi Mehmed', 'II. Murad'],
    ),
    GroupCategory(
      id: 'gezegenler',
      level: 0,
      titleTr: 'Gezegenler',
      titleEn: 'Planets',
      members: ['Merkür', 'Venüs', 'Mars', 'Jüpiter', 'Satürn', 'Uranüs', 'Neptün'],
    ),
    GroupCategory(
      id: 'gokkusagi',
      level: 0,
      titleTr: 'Gökkuşağının renkleri',
      titleEn: 'Colours of the rainbow',
      members: ['Kırmızı', 'Turuncu', 'Sarı', 'Yeşil', 'Mavi', 'Lacivert', 'Mor'],
    ),
    GroupCategory(
      id: 'muzik',
      level: 0,
      titleTr: 'Müzik türleri',
      titleEn: 'Music genres',
      members: ['Rock', 'Caz', 'Rap', 'Pop', 'Blues', 'Reggae', 'Metal'],
    ),
    GroupCategory(
      id: 'top-sporlari',
      level: 0,
      titleTr: 'Topla oynanan sporlar',
      titleEn: 'Sports played with a ball',
      members: ['Futbol', 'Basketbol', 'Voleybol', 'Hentbol', 'Tenis', 'Golf', 'Beyzbol', 'Ragbi'],
    ),
    GroupCategory(
      id: 'kitalar',
      level: 0,
      titleTr: 'Kıtalar',
      titleEn: 'Continents',
      members: ['Asya', 'Avrupa', 'Afrika', 'Antarktika', 'Okyanusya', 'Kuzey Amerika', 'Güney Amerika'],
    ),
    GroupCategory(
      id: 'bolgeler',
      level: 0,
      titleTr: 'Türkiye’nin coğrafi bölgeleri',
      titleEn: 'Geographical regions of Türkiye',
      members: ['Marmara', 'Ege', 'Akdeniz', 'Karadeniz', 'İç Anadolu', 'Doğu Anadolu', 'Güneydoğu Anadolu'],
    ),
    GroupCategory(
      id: 'baskentler',
      level: 0,
      titleTr: 'Avrupa başkentleri',
      titleEn: 'European capitals',
      members: ['Paris', 'Roma', 'Berlin', 'Madrid', 'Viyana', 'Atina', 'Lizbon', 'Prag', 'Oslo'],
    ),
    GroupCategory(
      id: 'cicekler',
      level: 0,
      titleTr: 'Çiçekler',
      titleEn: 'Flowers',
      members: ['Lale', 'Gül', 'Papatya', 'Menekşe', 'Orkide', 'Zambak', 'Sümbül', 'Nergis', 'Lavanta'],
      lookalikes: ['Safran'],
    ),
    GroupCategory(
      id: 'agaclar',
      level: 0,
      titleTr: 'Ağaçlar',
      titleEn: 'Trees',
      members: ['Çınar', 'Meşe', 'Kavak', 'Söğüt', 'Ladin', 'Köknar', 'Akasya', 'Gürgen', 'Çam'],
      lookalikes: ['Mersin'],
    ),
    GroupCategory(
      id: 'hava',
      level: 0,
      titleTr: 'Hava durumunda',
      titleEn: 'In the weather forecast',
      members: ['Yağmur', 'Kar', 'Dolu', 'Sis', 'Fırtına', 'Rüzgâr', 'Kırağı', 'Çiğ'],
    ),
    GroupCategory(
      id: 'organlar',
      level: 0,
      titleTr: 'İç organlar',
      titleEn: 'Internal organs',
      members: ['Kalp', 'Akciğer', 'Böbrek', 'Karaciğer', 'Mide', 'Dalak', 'Pankreas'],
    ),
    GroupCategory(
      id: 'mutfak',
      level: 0,
      titleTr: 'Mutfak gereçleri',
      titleEn: 'Kitchen tools',
      members: ['Tava', 'Tencere', 'Kepçe', 'Rende', 'Süzgeç', 'Oklava', 'Cezve', 'Merdane'],
      lookalikes: ['Leğen'],
    ),
    GroupCategory(
      id: 'metaller',
      level: 0,
      titleTr: 'Metaller',
      titleEn: 'Metals',
      members: ['Altın', 'Gümüş', 'Demir', 'Bakır', 'Çinko', 'Kurşun', 'Kalay', 'Cıva'],
    ),
    // Orta: hanların ve camilerin çoğu UNESCO alanında; üçü aynı gün çıkmasın.
    GroupCategory(
      id: 'hanlar',
      level: 1,
      titleTr: 'Tarihi hanlar',
      titleEn: 'Historic hans',
      members: ['Koza Han', 'Emir Han', 'Fidan Han', 'Pirinç Han', 'Geyve Han', 'Kapan Han'],
    ),
    GroupCategory(
      id: 'camiler',
      level: 1,
      titleTr: 'Tarihi camiler',
      titleEn: 'Historic mosques',
      members: ['Ulu Cami', 'Yeşil Cami', 'Muradiye Camii', 'Emir Sultan Camii', 'Orhan Camii', 'Yıldırım Camii'],
    ),
    GroupCategory(
      id: 'unesco',
      level: 1,
      titleTr: 'UNESCO Dünya Mirası listesinde',
      titleEn: 'On the UNESCO World Heritage List',
      members: ['Cumalıkızık', 'Hanlar Bölgesi', 'Yeşil Külliye', 'Muradiye Külliyesi', 'Yıldırım Külliyesi', 'Orhan Gazi Külliyesi', 'Eski Kaplıca'],
    ),
    GroupCategory(
      id: 'ipekcilik',
      level: 1,
      titleTr: 'İpekçilikte',
      titleEn: 'In silk making',
      members: ['Koza', 'İpek böceği', 'Dut yaprağı', 'Çile', 'Dokuma tezgâhı', 'İpek'],
    ),
    // Cumalıkızık UNESCO grubunda (aynı zorluk); Hamamlıkızık karoya sığmıyor.
    GroupCategory(
      id: 'koyler',
      level: 1,
      titleTr: 'Bursa’nın tarihi köyleri',
      titleEn: 'Historic villages of Bursa',
      members: ['Gölyazı', 'Misi', 'Tirilye', 'Saitabat', 'Kumyaka'],
    ),
    GroupCategory(
      id: 'satranc',
      level: 1,
      titleTr: 'Satranç taşları',
      titleEn: 'Chess pieces',
      members: ['Şah', 'Vezir', 'Kale', 'Fil', 'At', 'Piyon'],
    ),
    GroupCategory(
      id: 'iskambil',
      level: 1,
      titleTr: 'İskambilde',
      titleEn: 'In a deck of cards',
      members: ['Maça', 'Kupa', 'Karo', 'Sinek', 'Papaz', 'Kız', 'Vale', 'As', 'Joker'],
      lookalikes: ['Kart'],
    ),
    GroupCategory(
      id: 'telli',
      level: 1,
      titleTr: 'Telli çalgılar',
      titleEn: 'String instruments',
      members: ['Bağlama', 'Ud', 'Kanun', 'Gitar', 'Keman', 'Arp', 'Kemençe', 'Banjo'],
    ),
    GroupCategory(
      id: 'uflemeli',
      level: 1,
      titleTr: 'Üflemeli çalgılar',
      titleEn: 'Wind instruments',
      members: ['Ney', 'Zurna', 'Kaval', 'Flüt', 'Trompet', 'Saksafon', 'Klarnet', 'Mızıka'],
    ),
    GroupCategory(
      id: 'sinema',
      level: 1,
      titleTr: 'Film türleri',
      titleEn: 'Film genres',
      members: ['Komedi', 'Dram', 'Korku', 'Gerilim', 'Western', 'Belgesel', 'Animasyon', 'Bilimkurgu', 'Fantastik'],
    ),
    GroupCategory(
      id: 'baharat',
      level: 1,
      titleTr: 'Baharatlar',
      titleEn: 'Spices',
      members: ['Kimyon', 'Tarçın', 'Karabiber', 'Pul biber', 'Kekik', 'Sumak', 'Zencefil', 'Zerdeçal', 'Safran'],
      lookalikes: ['Nane'],
    ),
    GroupCategory(
      id: 'burclar',
      level: 1,
      titleTr: 'Burçlar',
      titleEn: 'Zodiac signs',
      members: ['Koç', 'Boğa', 'İkizler', 'Yengeç', 'Aslan', 'Başak', 'Terazi', 'Akrep', 'Yay', 'Oğlak', 'Kova', 'Balık'],
    ),
    GroupCategory(
      id: 'para',
      level: 1,
      titleTr: 'Para birimleri',
      titleEn: 'Currencies',
      members: ['Euro', 'Dolar', 'Sterlin', 'Ruble', 'Yuan', 'Peso', 'Rupi'],
    ),
    // Keşiş Dağı, Uludağ'ın eski adı (eski adlar grubunda).
    GroupCategory(
      id: 'daglar',
      level: 1,
      titleTr: 'Türkiye’nin dağları',
      titleEn: 'Mountains of Türkiye',
      members: ['Ağrı', 'Erciyes', 'Palandöken', 'Uludağ', 'Kaçkar', 'Nemrut', 'Süphan', 'Munzur', 'Bolkar'],
      lookalikes: ['Keşiş Dağı'],
    ),
    GroupCategory(
      id: 'donanim',
      level: 1,
      titleTr: 'Bilgisayar donanımı',
      titleEn: 'Computer hardware',
      members: ['Anakart', 'İşlemci', 'Ekran kartı', 'Klavye', 'Fare', 'Monitör', 'Hoparlör', 'Modem'],
    ),
    GroupCategory(
      id: 'bilim',
      level: 1,
      titleTr: 'Bilim insanları',
      titleEn: 'Scientists',
      members: ['Newton', 'Einstein', 'Curie', 'Darwin', 'Galileo', 'Tesla', 'Edison', 'Aziz Sancar', 'Cahit Arf'],
    ),
    // Zor
    GroupCategory(
      id: 'kaplicalar',
      level: 2,
      titleTr: 'Kaplıcalar',
      titleEn: 'Thermal baths',
      members: ['Çekirge', 'Eski Kaplıca', 'Yeni Kaplıca', 'Kükürtlü', 'Oylat'],
    ),
    GroupCategory(
      id: 'sular',
      level: 2,
      titleTr: 'Bursa’nın gölleri ve dereleri',
      titleEn: 'Lakes and streams of Bursa',
      members: ['Uluabat Gölü', 'İznik Gölü', 'Nilüfer Çayı', 'Gökdere', 'Deliçay', 'Cilimboz'],
    ),
    GroupCategory(
      id: 'muzeler',
      level: 2,
      titleTr: 'Bursa müzeleri',
      titleEn: 'Museums of Bursa',
      members: [
        'Kent Müzesi',
        'Karagöz Müzesi',
        'Arkeoloji Müzesi',
        'Atatürk Evi',
        'Panorama 1326',
        'Mütareke Evi',
        'Uluumay Müzesi',
        'Tofaş Müzesi',
      ],
    ),
    GroupCategory(
      id: 'karagoz',
      level: 2,
      titleTr: 'Karagöz oyununun karakterleri',
      titleEn: 'Characters of the Karagöz shadow play',
      members: ['Hacivat', 'Tuzsuz Deli Bekir', 'Zenne', 'Beberuhi', 'Tiryaki', 'Kayserili'],
    ),
    GroupCategory(
      id: 'goller',
      level: 2,
      titleTr: 'Türkiye’nin gölleri',
      titleEn: 'Lakes of Türkiye',
      members: ['Van Gölü', 'Tuz Gölü', 'Beyşehir Gölü', 'Eğirdir Gölü', 'Salda Gölü', 'Abant Gölü', 'Burdur Gölü'],
    ),
    // Kapılar Kültür Portalı'ndan; batık bazilika 2014'te İznik Gölü'nde bulundu.
    GroupCategory(
      id: 'iznik',
      level: 2,
      titleTr: 'İznik deyince',
      titleEn: 'Think İznik',
      members: ['Çini', 'Konsil', 'Nikaia', 'Lefke Kapısı', 'İstanbul Kapısı', 'Batık bazilika'],
    ),
    GroupCategory(
      id: 'diller',
      level: 2,
      titleTr: 'Programlama dilleri',
      titleEn: 'Programming languages',
      members: ['Python', 'Java', 'Swift', 'Kotlin', 'Rust', 'Ruby', 'Scala'],
    ),
    GroupCategory(
      id: 'kod',
      level: 2,
      titleTr: 'Kod yazarken',
      titleEn: 'When coding',
      members: ['Algoritma', 'Döngü', 'Değişken', 'Fonksiyon', 'Derleyici', 'Veritabanı', 'Arayüz'],
    ),
    GroupCategory(
      id: 'matematik',
      level: 2,
      titleTr: 'Matematik terimleri',
      titleEn: 'Maths terms',
      members: ['Türev', 'İntegral', 'Limit', 'Logaritma', 'Matris', 'Vektör', 'Olasılık', 'Asal sayı'],
    ),
    GroupCategory(
      id: 'soygazlar',
      level: 2,
      titleTr: 'Soygazlar',
      titleEn: 'Noble gases',
      members: ['Helyum', 'Neon', 'Argon', 'Kripton', 'Ksenon', 'Radon'],
    ),
    // Kale, top, vuruş, kart, kupa, as futbolda da geçer.
    GroupCategory(
      id: 'futbol',
      level: 2,
      titleTr: 'Futbol terimleri',
      titleEn: 'Football terms',
      members: ['Ofsayt', 'Korner', 'Penaltı', 'Frikik', 'Taç', 'Faul', 'Aut'],
      lookalikes: ['Kale', 'Top', 'Vuruş', 'Kart', 'Kupa', 'As'],
    ),
    GroupCategory(
      id: 'asiklar',
      level: 2,
      titleTr: 'Halk hikâyelerinin âşıkları',
      titleEn: 'Lovers of Turkish folk tales',
      members: ['Leyla', 'Mecnun', 'Ferhat', 'Şirin', 'Kerem', 'Aslı', 'Tahir', 'Arzu', 'Kamber'],
    ),
    // Tuğrul, Türk mitolojisinde efsanevi bir kuş da (kuş ve insan adlarında).
    GroupCategory(
      id: 'yaratiklar',
      level: 2,
      titleTr: 'Efsanevi yaratıklar',
      titleEn: 'Mythical creatures',
      members: ['Ejderha', 'Tepegöz', 'Şahmeran', 'Pegasus', 'Medusa', 'Kraken', 'Minotor', 'Sfenks'],
      lookalikes: ['Tuğrul'],
    ),
    GroupCategory(
      id: 'italyan',
      level: 2,
      titleTr: 'İtalyan mutfağından',
      titleEn: 'From Italian cuisine',
      members: ['Pizza', 'Lazanya', 'Risotto', 'Tiramisu', 'Pesto', 'Ravioli'],
    ),
    GroupCategory(
      id: 'hamur',
      level: 2,
      titleTr: 'Hamur işleri',
      titleEn: 'Pastries and breads',
      members: ['Börek', 'Gözleme', 'Mantı', 'Pide', 'Lahmacun', 'Poğaça', 'Simit', 'Açma'],
      lookalikes: ['Cantık', 'Tahinli pide'],
    ),
    GroupCategory(
      id: 'tatlilar',
      level: 2,
      titleTr: 'Tatlılar',
      titleEn: 'Desserts',
      members: ['Baklava', 'Künefe', 'Sütlaç', 'Aşure', 'Revani', 'Kazandibi', 'Tulumba', 'Lokum'],
      lookalikes: ['Kemalpaşa tatlısı', 'Kestane şekeri', 'Akide'],
    ),
    GroupCategory(
      id: 'kahve',
      level: 2,
      titleTr: 'Kahve çeşitleri',
      titleEn: 'Kinds of coffee',
      members: ['Espresso', 'Latte', 'Americano', 'Mocha', 'Filtre kahve', 'Türk kahvesi', 'Frappe'],
    ),
    // En zor
    GroupCategory(
      id: 'sekeri',
      level: 3,
      titleTr: 'Arkasına “şekeri” gelir',
      titleEn: 'Add “şekeri” (sugar, candy) after it',
      members: ['Pamuk', 'Akide', 'Bayram', 'Badem', 'Nane', 'Kan', 'Elma'],
      lookalikes: ['Gül', 'Zencefil'],
    ),
    GroupCategory(
      id: 'teleferik',
      level: 3,
      titleTr: 'Teleferik istasyonları',
      titleEn: 'Cable car stations',
      members: ['Teferrüç', 'Kadıyayla', 'Sarıalan', 'Oteller'],
    ),
    GroupCategory(
      id: 'bursaspor',
      level: 3,
      titleTr: 'Bursaspor deyince',
      titleEn: 'Think Bursaspor',
      members: ['Timsah', 'Yeşil-beyaz', 'Teksas', '1963', '2010', 'Ertuğrul Sağlam'],
    ),
    GroupCategory(
      id: 'eski-adlar',
      level: 3,
      titleTr: 'Yerlerin eski adları',
      titleEn: 'Old place names',
      members: ['Prusa', 'Kios', 'Keşiş Dağı', 'Mihaliç', 'Nikaia', 'Apolyont'],
      lookalikes: ['Tirilye', 'Misi'],
    ),
    GroupCategory(
      id: 'altin',
      level: 3,
      titleTr: 'Önüne “Altın” gelir',
      titleEn: 'Add “Altın” (golden) before it',
      members: ['Portakal', 'Kelebek', 'Oran', 'Vuruş', 'Gün', 'Boynuz', 'Koza', 'Top'],
      lookalikes: ['Aslan', 'Başak', 'Balık'],
    ),
    GroupCategory(
      id: 'kara',
      level: 3,
      titleTr: 'Önüne “Kara” gelir',
      titleEn: 'Add “Kara” (black) before it',
      members: ['Deniz', 'Kalem', 'Tahta', 'Lahana', 'Kutu', 'Sevda', 'Para'],
      lookalikes: ['Çam', 'Kavak', 'Afrika', 'Sinek', 'Komedi'],
    ),
    GroupCategory(
      id: 'yesil',
      level: 3,
      titleTr: 'Önüne “Yeşil” gelir',
      titleEn: 'Add “Yeşil” (green) before it',
      members: ['Bursa', 'Türbe', 'Çay', 'Işık', 'Kart', 'Alan', 'Çam', 'Mercimek'],
      lookalikes: ['Karadeniz'],
    ),
    GroupCategory(
      id: 'gok',
      level: 3,
      titleTr: 'Önüne “Gök” gelir',
      titleEn: 'Add “Gök” (sky) before it',
      members: ['Yüzü', 'Kuşağı', 'Delen', 'Türk', 'Ada', 'Bilim', 'Kubbe'],
      lookalikes: ['Mavi'],
    ),
    GroupCategory(
      id: 'deniz',
      level: 3,
      titleTr: 'Önüne “Deniz” gelir',
      titleEn: 'Add “Deniz” (sea) before it',
      members: ['Kızı', 'Feneri', 'Yıldızı', 'Altı', 'Kabuğu', 'Aşırı', 'Kenarı'],
    ),
    GroupCategory(
      id: 'kemigi',
      level: 3,
      titleTr: 'Arkasına “kemiği” gelir',
      titleEn: 'Add “kemiği” (bone) after it',
      members: ['Kaval', 'Kürek', 'Köprücük', 'Uyluk', 'Elmacık', 'Leğen', 'Kalça', 'Çene'],
      lookalikes: ['Balık', 'Fil'],
    ),
    GroupCategory(
      id: 'tasi',
      level: 3,
      titleTr: 'Arkasına “taşı” gelir',
      titleEn: 'Add “taşı” (stone) after it',
      members: ['Mihenk', 'Köşe', 'Yapı', 'Kilit', 'Değirmen', 'Sınır', 'Mezar', 'Kaldırım'],
      lookalikes: ['Böbrek'],
    ),
    GroupCategory(
      id: 'palindrom',
      level: 3,
      titleTr: 'Tersten de aynı okunur',
      titleEn: 'Reads the same backwards',
      members: ['Kabak', 'Kazak', 'Kepek', 'Kırık', 'Küllük', 'Radar', 'Neden', 'Ses', 'Kayak', 'Ege', 'Pop', 'Kavak', 'Sis', 'Yay'],
    ),
    GroupCategory(
      id: 'il-anlam',
      level: 3,
      titleTr: 'İl adı, başka anlamı da var',
      titleEn: 'Provinces that are also words',
      members: ['Tokat', 'Ordu', 'Batman', 'Aydın', 'Uşak', 'Ağrı', 'Mersin'],
    ),
    GroupCategory(
      id: 'japonca',
      level: 3,
      titleTr: 'Japoncadan gelen sözcükler',
      titleEn: 'Words from Japanese',
      members: ['Emoji', 'Karaoke', 'Tsunami', 'Origami', 'Karate', 'Bonsai', 'Sudoku', 'Judo'],
    ),
    GroupCategory(
      id: 'tavla',
      level: 3,
      titleTr: 'Tavlada duyulur',
      titleEn: 'Heard at backgammon',
      members: ['Şeşbeş', 'Düşeş', 'Hepyek', 'Dubara', 'Mars', 'Pul', 'Zar'],
    ),
    GroupCategory(
      id: 'kus-isim',
      level: 3,
      titleTr: 'Hem kuş hem insan adı',
      titleEn: 'Both a bird and a name',
      members: ['Kartal', 'Doğan', 'Şahin', 'Kumru', 'Toygar', 'Turgay', 'Sungur', 'Tuğrul'],
    ),
  ];

  /// 17 Aralık 2026 (gün 350): havuz büyümeden önceki sürümün bulmacası aynen. O gün başlanmış oyunun kaydı bulmacanın
  /// imzasıyla (grupların kelimeleri, sırasıyla) okunur; değişseydi ilerleme silinirdi. Gruplar zorluk sırasıyla.
  static const frozenDay = 350;
  static const _frozenGroups = <(String, List<String>)>[
    ('padisahlar', ['Çelebi Mehmed', 'Yıldırım Bayezid', 'Osman Gazi', 'II. Murad']),
    ('unesco', ['Cumalıkızık', 'Muradiye Külliyesi', 'Hanlar Bölgesi', 'Yıldırım Külliyesi']),
    ('kaplicalar', ['Kükürtlü', 'Oylat', 'Çekirge', 'Yeni Kaplıca']),
    ('eski-adlar', ['Keşiş Dağı', 'Prusa', 'Kios', 'Mihaliç']),
  ];
  static const _frozenBoard = [
    ...['Muradiye Külliyesi', 'Çekirge', 'Kükürtlü', 'Kios', 'Yıldırım Külliyesi', 'Yıldırım Bayezid', 'Keşiş Dağı', 'Yeni Kaplıca'],
    ...['Cumalıkızık', 'Çelebi Mehmed', 'II. Murad', 'Oylat', 'Prusa', 'Hanlar Bölgesi', 'Mihaliç', 'Osman Gazi'],
  ];

  static final _schedules = Expando<_Schedule>('GroupBank.schedule');

  /// Günün bulmacası: her zorluktan bir grup, her gruptan günün diğer gruplarına uymayan 4 kelime. Herkese aynı gün aynı
  /// bulmaca ([dayNumber] tohum). Son [cooldownDays] günde çıkan grup seçilmez; kelimelerde de en uzun süredir
  /// çıkmayanlar önce gelir. Geçmiş [frozenDay]'den başlayıp gün gün aynı kurallarla hesaplanır (bir kez, sonra bellekte;
  /// bir yıl ~10 ms). Daha önceki günler geçmişsiz kurulur (kaydı zaten okunmaz).
  static GroupPuzzle daily(int dayNumber, {List<GroupCategory> bank = categories}) {
    if (dayNumber < frozenDay) return _build(dayNumber, bank, const {}, const {});
    return (_schedules[bank] ??= _Schedule(bank)).dayAt(dayNumber);
  }

  static GroupPuzzle _frozen(List<GroupCategory> bank) {
    GroupCategory byId(String id) => bank.firstWhere((c) => c.id == id);
    return GroupPuzzle(groups: [for (final (id, words) in _frozenGroups) PuzzleGroup(byId(id), words)], board: _frozenBoard);
  }

  /// [lastCategory] / [lastWord]: grubun / kelimenin en son çıktığı gün.
  static GroupPuzzle _build(int day, List<GroupCategory> bank, Map<String, int> lastCategory, Map<String, int> lastWord) {
    final rnd = math.Random(day * 7919 + 13);
    final byLevel = <int, List<GroupCategory>>{};
    for (final c in bank) {
      (byLevel[c.level] ??= []).add(c);
    }
    final levels = (byLevel.keys.toList()..sort()).take(groupCount);
    // Her zorlukta adaylar: dinlenmişler karışık sırayla önde, sonra en uzun süredir çıkmayandan başlayarak öbürleri.
    final ranked = [
      for (final lv in levels) _rank(byLevel[lv]!, day, lastCategory, rnd),
    ];
    final picked = _pick(ranked, const []);
    if (picked == null) throw StateError('Dörtlü Bul: bankadan bulmaca kurulamadı');
    final groups = [for (final c in picked) PuzzleGroup(c, _words(c, picked, lastWord, rnd))];
    final board = [for (final g in groups) ...g.words]..shuffle(rnd);
    return GroupPuzzle(groups: groups, board: board);
  }

  static List<GroupCategory> _rank(List<GroupCategory> list, int day, Map<String, int> last, math.Random rnd) {
    bool rested(GroupCategory c) => switch (last[c.id]) {
      final l? => day - l > cooldownDays,
      null => true,
    };
    final fresh = [for (final c in list) if (rested(c)) c]..shuffle(rnd);
    final tired = [for (final c in list) if (!rested(c)) c]..sort((a, b) => last[a.id]!.compareTo(last[b.id]!));
    return [...fresh, ...tired];
  }

  /// Sırayla her zorluktan, seçilenlerle birlikte kurulabilen ilk aday (yoksa bir önceki zorlukta sonraki aday).
  static List<GroupCategory>? _pick(List<List<GroupCategory>> ranked, List<GroupCategory> chosen) {
    if (chosen.length == ranked.length) return chosen;
    for (final c in ranked[chosen.length]) {
      final next = [...chosen, c];
      if (!next.every((g) => _usable(g, next).length >= groupSize)) continue;
      final done = _pick(ranked, next);
      if (done != null) return done;
    }
    return null;
  }

  /// Grubun, tahtadaki diğer grupların üyesi ya da benzeri olmayan kelimeleri.
  static List<String> _usable(GroupCategory c, List<GroupCategory> board) {
    final blocked = {
      for (final o in board)
        if (o.id != c.id) ...[...o.members, ...o.lookalikes],
    };
    return [for (final w in c.members) if (!blocked.contains(w)) w];
  }

  /// En uzun süredir çıkmayan 4 kelime (hiç çıkmamış en önde); eşitler arasında günün karışık sırası.
  static List<String> _words(GroupCategory c, List<GroupCategory> board, Map<String, int> lastWord, math.Random rnd) {
    final pool = _usable(c, board)..shuffle(rnd);
    final order = {for (var i = 0; i < pool.length; i++) pool[i]: i};
    pool.sort((a, b) {
      final byAge = (lastWord[a] ?? -1).compareTo(lastWord[b] ?? -1);
      return byAge != 0 ? byAge : order[a]!.compareTo(order[b]!);
    });
    return pool.take(groupSize).toList();
  }
}

/// Bir bankanın [GroupBank.frozenDay]'den bugüne gün gün bulmacaları (bekleme süresi için geçmiş gerekir).
class _Schedule {
  _Schedule(this.bank);

  final List<GroupCategory> bank;
  final _days = <GroupPuzzle>[];
  final _lastCategory = <String, int>{};
  final _lastWord = <String, int>{};

  GroupPuzzle dayAt(int day) {
    while (_days.length <= day - GroupBank.frozenDay) {
      final d = GroupBank.frozenDay + _days.length;
      final p = d == GroupBank.frozenDay && identical(bank, GroupBank.categories)
          ? GroupBank._frozen(bank)
          : GroupBank._build(d, bank, _lastCategory, _lastWord);
      for (final g in p.groups) {
        _lastCategory[g.category.id] = d;
        for (final w in g.words) {
          _lastWord[w] = d;
        }
      }
      _days.add(p);
    }
    return _days[day - GroupBank.frozenDay];
  }
}

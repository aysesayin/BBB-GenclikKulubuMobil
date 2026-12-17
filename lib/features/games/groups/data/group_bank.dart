import 'dart:math' as math;

/// Dörtlü Bul grubu: başlık (tr/en) ve gruba uyan kelimeler. Bulmaca her gruptan 4 kelime alır.
class GroupCategory {
  const GroupCategory({required this.id, required this.level, required this.titleTr, required this.titleEn, required this.members});

  final String id;

  /// Zorluk: 0 kolay (sarı) … 3 en zor (pembe). Günün bulmacası her zorluktan bir grup alır; aynı zorluktaki iki grup
  /// aynı gün hiç çıkmaz. Birbirine karışabilecek gruplar (ör. camiler ile UNESCO alanları) bu yüzden aynı zorluktadır.
  final int level;
  final String titleTr;
  final String titleEn;

  /// Gruba uyan kelimeler. Başka zorluktaki bir gruba da gerçekten uyan kelime iki listede de yazılır: o iki grup aynı
  /// gün çıkarsa kelime hiçbirinde kullanılmaz (bulmacada tek doğru cevap olsun).
  final List<String> members;

  String title(String locale) => locale == 'en' ? titleEn : titleTr;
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

/// Dörtlü Bul kelime bankası. İçerik Bursa'dan ve doğrulanmış bilgiler (ilçeler, UNESCO "Bursa ve Cumalıkızık" bileşenleri,
/// teleferik istasyonları …). Kelime en çok iki sözcük olsun ve her satırı ~11 harfi geçmesin: karo dar (4 sütun),
/// ekran çok sözcüklüyü iki satıra böler ve sığmayanı küçültür.
///
/// Farklı zorluktaki gruplar aynı gün çıkabildiği için birine uyan kelime ötekine de uymamalı. Bilerek yapılanlar:
/// - Padişahlar ilçelerle aynı zorlukta: "Osman Gazi", "Orhan Gazi" Osmangazi / Orhangazi ilçesi sanılabilir.
/// - İznik ilçelerde yok: UNESCO Geçici Listesi'nde, aday; UNESCO grubuna uyar sanılabilir.
/// - Eski Kaplıca hem kaplıcalarda hem UNESCO'da: Hüdavendigar Külliyesi'nin hamamı olarak Dünya Mirası alanında.
/// - Su grubunun 4 kelimesi hep birlikte çıkar; "Nilüfer Çayı" tahtadayken "Nilüfer" ilçe olarak tek anlamlıdır.
/// - "şekeri" grubunda Kestane yok (Bursa lezzeti sanılır); Karagöz'de Çelebi yok (Çelebi Mehmed sanılır); lezzetlerde
///   Mihaliç peyniri yok (Mihaliç, Karacabey'in eski adı olarak eski adlar grubunda).
abstract final class GroupBank {
  static const groupSize = 4;
  static const groupCount = 4;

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
      members: ['Uluabat Gölü', 'İznik Gölü', 'Nilüfer Çayı', 'Gökdere'],
    ),
    GroupCategory(
      id: 'muzeler',
      level: 2,
      titleTr: 'Bursa müzeleri',
      titleEn: 'Museums of Bursa',
      members: ['Kent Müzesi', 'Karagöz Müzesi', 'Arkeoloji Müzesi', 'Atatürk Evi', 'Panorama 1326'],
    ),
    GroupCategory(
      id: 'karagoz',
      level: 2,
      titleTr: 'Karagöz oyununun karakterleri',
      titleEn: 'Characters of the Karagöz shadow play',
      members: ['Hacivat', 'Tuzsuz Deli Bekir', 'Zenne', 'Beberuhi', 'Tiryaki', 'Kayserili'],
    ),
    // En zor
    GroupCategory(
      id: 'sekeri',
      level: 3,
      titleTr: 'Arkasına “şekeri” gelir',
      titleEn: 'Add “şekeri” (sugar, candy) after it',
      members: ['Pamuk', 'Akide', 'Bayram', 'Badem', 'Nane', 'Kan', 'Elma'],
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
      members: ['Timsah', 'Yeşil-beyaz', 'Teksas', '1963'],
    ),
    GroupCategory(
      id: 'eski-adlar',
      level: 3,
      titleTr: 'Yerlerin eski adları',
      titleEn: 'Old place names',
      members: ['Prusa', 'Kios', 'Keşiş Dağı', 'Mihaliç'],
    ),
  ];

  /// Günün bulmacası: her zorluktan bir grup, her gruptan seçilen günün diğer gruplarına uymayan 4 kelime. Herkese
  /// aynı gün aynı bulmaca ([dayNumber] tohum).
  static GroupPuzzle daily(int dayNumber, {List<GroupCategory> bank = categories}) {
    final rnd = math.Random(dayNumber * 7919 + 13);
    final byLevel = <int, List<GroupCategory>>{};
    for (final c in bank) {
      (byLevel[c.level] ??= []).add(c);
    }
    final levels = byLevel.keys.toList()..sort();
    for (var attempt = 0; attempt < 200; attempt++) {
      final picked = [for (final lv in levels.take(groupCount)) byLevel[lv]![rnd.nextInt(byLevel[lv]!.length)]];
      final groups = <PuzzleGroup>[];
      for (final c in picked) {
        final others = {
          for (final o in picked)
            if (o != c) ...o.members,
        };
        final pool = [for (final w in c.members) if (!others.contains(w)) w]..shuffle(rnd);
        if (pool.length < groupSize) break;
        groups.add(PuzzleGroup(c, pool.take(groupSize).toList()));
      }
      if (groups.length == groupCount) {
        final board = [for (final g in groups) ...g.words]..shuffle(rnd);
        return GroupPuzzle(groups: groups, board: board);
      }
    }
    throw StateError('Dörtlü Bul: bankadan bulmaca kurulamadı');
  }
}

import '../../../../core/theme/locale_controller.dart';

/// Yılın ne anlattığı: kart yıl açılmadan da gösterir ("Kent Müzesi · müze olarak açılışı"), soru tek anlamlı olsun.
enum LandmarkEvent { built, opened, museum, declared }

/// Kartın ikonu ve çizimi. [civic]: okul, otel, hastane gibi kamu binası.
enum LandmarkKind { mosque, han, tower, monument, culture, factory, park, cableCar, museum, rail, stadium, bridge, bath, church, civic }

/// Hangisi Daha Eski? kartı: Bursa yapısı ve yılı.
class Landmark {
  const Landmark({required this.id, required this.nameTr, required this.nameEn, required this.year, required this.event, required this.kind});

  final String id;
  final String nameTr;
  final String nameEn;
  final int year;
  final LandmarkEvent event;
  final LandmarkKind kind;

  String name(String locale) => LocaleController.trOrEn(locale) == 'en' ? nameEn : nameTr;
}

/// Yıllar kaynaklardan tek tek doğrulandı (16 Ara 2026: İslâm Ansiklopedisi, Kültür Varlıkları, Tarım ve Orman
/// Bakanlığı, Atatürk Ansiklopedisi, işletmelerin kendi sayfaları; 17 Ara 2026 eklenenler: Kültür Portalı / Kültür
/// Envanteri (Kültür ve Turizm Bakanlığı, Bursa İl Kültür ve Turizm Müdürlüğü), turkishmuseums.com (Bakanlık),
/// Bursa Büyükşehir, TÜBİTAK, Vikipedi). Her kaydın kaynağı üstündeki `// Kaynak:` satırında. Yalnız kesin yılı olanlar
/// ve her yıl bir kez: yeniden yapılan ya da yalnız yüzyılı bilinen yapılar (Yeşil Cami 1419/1424, Irgandı Köprüsü,
/// Emir Han, Bedesten, Eski Kaplıca …), kaynakları çelişenler (Mahmut Çelebi Camii 1422/1442, Alaaddin Bey Camii
/// 1326/1335, Panorama 1326 2018/2019, GUHEM 2020/2021, Yenişehir Havalimanı 2000/2001) ve yılı kesin olmayan Roma/
/// Bizans kalıntıları (İznik Roma Tiyatrosu, surlar, kapılar) bilerek yok. Müzelerde yıl müze olarak açılış, parkta
/// milli park ilanıdır.
///
/// Yakın yıllar (±5) günün sırasında yan yana gelmez ([spaced]): hem tahmine kalan çift olmaz hem de kaynaklar arası
/// bir iki yıllık fark (hicrî yılın iki miladî yıla düşmesi gibi) hiçbir sorunun cevabını değiştiremez.
abstract final class Landmarks {
  /// Yan yana iki kartın yılları en az bu kadar ayrı: ±5 yıl yakın çift tahmine kalır, adil değil.
  static const fairGap = 6;

  /// [order]'ı, yan yana gelen iki kartın yılları en az [gap] yıl ayrı olacak biçimde yeniden dizer. Saf: girdiyi
  /// değiştirmez, aynı girdiye hep aynı sonucu verir (günün tohumlu karıştırmasından sonra çağrılınca herkese aynı gün
  /// aynı sıra). Sıra elden geldiğince korunur: her adımda kalanlardan sıradaki ilk uyan kart eklenir; hiçbiri uymazsa
  /// sıradaki kart dizide iki komşusuna da uyan ilk araya girer, o da yoksa sona eklenir (havuz izin vermiyorsa;
  /// bugünkü havuzda testte görülmez). Zaten aralıklı bir sıra olduğu gibi döner.
  static List<Landmark> spaced(List<Landmark> order, {int gap = fairGap}) {
    bool apart(Landmark a, Landmark b) => (a.year - b.year).abs() >= gap;
    final pending = [...order];
    final out = <Landmark>[];
    while (pending.isNotEmpty) {
      final i = out.isEmpty ? 0 : pending.indexWhere((x) => apart(x, out.last));
      if (i >= 0) {
        out.add(pending.removeAt(i));
        continue;
      }
      final x = pending.removeAt(0);
      var at = -1;
      for (var k = 0; k < out.length && at < 0; k++) {
        if (apart(x, out[k]) && (k == 0 || apart(x, out[k - 1]))) at = k;
      }
      at < 0 ? out.add(x) : out.insert(at, x);
    }
    return out;
  }

  static const all = <Landmark>[
    // Kaynak: Kültür Envanteri (kitabe H. 734 / M. 1333), EN Vikipedi; Kültür Portalı 1333-34 der (komşular 1339'dan eski).
    Landmark(id: 'haci-ozbek-camii', nameTr: 'Hacı Özbek Camii (İznik)', nameEn: 'Hacı Özbek Mosque (İznik)', year: 1333, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (kapı kitabesi 1339); 16 Ara doğrulaması.
    Landmark(id: 'orhan-gazi-camii', nameTr: 'Orhan Gazi Camii', nameEn: 'Orhan Gazi Mosque', year: 1339, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: 16 Ara doğrulaması (İslâm Ansiklopedisi); EN Vikipedi Bursa zaman çizelgesi (1385 tamamlandı).
    Landmark(id: 'hudavendigar-camii', nameTr: 'Hüdavendigar Camii', nameEn: 'Hüdavendigar (Murad I) Mosque', year: 1385, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (1388, imarethane), TR Vikipedi (kitabe H. 790), turkishmuseums.com.
    Landmark(id: 'nilufer-hatun-imareti', nameTr: 'Nilüfer Hatun İmareti (İznik)', nameEn: 'Nilüfer Hatun Imaret (İznik)', year: 1388, event: LandmarkEvent.built, kind: LandmarkKind.han),
    // Kaynak: Kültür Envanteri (yapım 1390-1395), 16 Ara doğrulaması (İslâm Ansiklopedisi).
    Landmark(id: 'yildirim-camii', nameTr: 'Yıldırım Bayezid Camii', nameEn: 'Yıldırım Bayezid Mosque', year: 1395, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (minber kapısı kitabesi H. 802 / 1399-1400); 16 Ara doğrulaması.
    Landmark(id: 'ulu-cami', nameTr: 'Ulu Cami', nameEn: 'Grand Mosque (Ulu Cami)', year: 1399, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Envanteri (yaptıran Süleyman Çelebi, yapım 1406).
    Landmark(id: 'yildirim-turbesi', nameTr: 'Yıldırım Bayezid Türbesi', nameEn: 'Tomb of Bayezid I', year: 1406, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (Yeşil Cami ile birlikte 1421).
    Landmark(id: 'yesil-turbe', nameTr: 'Yeşil Türbe', nameEn: 'Green Tomb', year: 1421, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (kapı kemeri kitabesi 1425-26); 16 Ara doğrulaması.
    Landmark(id: 'muradiye-camii', nameTr: 'Muradiye Camii', nameEn: 'Muradiye Mosque', year: 1426, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Envanteri (Reyhan Paşa, 1431).
    Landmark(id: 'reyhan-pasa-hamami', nameTr: 'Reyhan Paşa Hamamı', nameEn: 'Reyhan Pasha Bath', year: 1431, event: LandmarkEvent.built, kind: LandmarkKind.bath),
    // Kaynak: Kültür Envanteri (kitabesine göre 1443, Hafsa Sultan).
    Landmark(id: 'hafsa-sultan-camii', nameTr: 'Hafsa Sultan (Bedrettin) Camii', nameEn: 'Hafsa Sultan (Bedrettin) Mosque', year: 1443, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (1449).
    Landmark(id: 'huma-hatun-turbesi', nameTr: 'Hüma Hatun Türbesi', nameEn: 'Tomb of Hüma Hatun', year: 1449, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (Umur Bey, 1454).
    Landmark(id: 'tuz-han', nameTr: 'Tuz Han', nameEn: 'Tuz Han (Salt Inn)', year: 1454, event: LandmarkEvent.built, kind: LandmarkKind.han),
    // Kaynak: Kültür Envanteri (kapı kitabesine göre 1456).
    Landmark(id: 'azep-bey-camii', nameTr: 'Azep Bey Camii', nameEn: 'Azep Bey Mosque', year: 1456, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Envanteri (kitabesinden 1471, Yahşi Bey).
    Landmark(id: 'ahmet-dai-camii', nameTr: 'Ahmet Dai Camii', nameEn: 'Ahmet Dai Mosque', year: 1471, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Envanteri (Sadrazam Davut Paşa, 1485).
    Landmark(id: 'davut-pasa-hamami', nameTr: 'Davut Paşa Hamamı', nameEn: 'Davut Pasha Bath', year: 1485, event: LandmarkEvent.built, kind: LandmarkKind.bath),
    // Kaynak: Kültür Envanteri (Kara Mustafa Paşa, 1490).
    Landmark(id: 'kara-mustafa-kaplicasi', nameTr: 'Kara Mustafa Kaplıcası', nameEn: 'Kara Mustafa Thermal Bath', year: 1490, event: LandmarkEvent.built, kind: LandmarkKind.bath),
    // Kaynak: Kültür Portalı (II. Bayezid, 1491); 16 Ara doğrulaması.
    Landmark(id: 'koza-han', nameTr: 'Koza Han', nameEn: 'Koza Han', year: 1491, event: LandmarkEvent.built, kind: LandmarkKind.han),
    // Kaynak: Kültür Portalı (Bülbül Hatun, Mimar Yakup, 1506).
    Landmark(id: 'sehzade-mahmut-turbesi', nameTr: 'Şehzade Mahmut Türbesi', nameEn: 'Tomb of Prince Mahmud', year: 1506, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (II. Bayezid, 1508); 16 Ara doğrulaması.
    Landmark(id: 'pirinc-han', nameTr: 'Pirinç Han', nameEn: 'Pirinç Han', year: 1508, event: LandmarkEvent.built, kind: LandmarkKind.han),
    // Kaynak: Kültür Portalı (Rüstem Paşa, 1552), Archnet (H. 960), EN Vikipedi Bursa zaman çizelgesi.
    Landmark(id: 'yeni-kaplica', nameTr: 'Yeni Kaplıca', nameEn: 'Yeni Kaplıca thermal bath', year: 1552, event: LandmarkEvent.built, kind: LandmarkKind.bath),
    // Kaynak: Kültür Envanteri (Kara Çelebizade Hüsamettin, 1594; onarımlar 1654, 1813, 1863).
    Landmark(id: 'setbasi-camii', nameTr: 'Setbaşı (Kara Çelebizade) Camii', nameEn: 'Setbaşı (Kara Çelebizade) Mosque', year: 1594, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Portalı (tüccar Abdal Çelebi, 1669, Nilüfer Çayı üzerinde).
    Landmark(id: 'abdal-koprusu', nameTr: 'Abdal Köprüsü', nameEn: 'Abdal Bridge', year: 1669, event: LandmarkEvent.built, kind: LandmarkKind.bridge),
    // Kaynak: Kültür Envanteri (İsmail Hakkı Bursevi, 1722; kitabe var).
    Landmark(id: 'ismail-hakki-camii', nameTr: 'İsmail Hakkı Tekke Camii', nameEn: 'İsmail Hakkı Tekke Mosque', year: 1722, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Envanteri (Bursa Kız Muallim Mektebi, yapım 1854).
    Landmark(id: 'kiz-muallim-mektebi', nameTr: 'Kız Muallim Mektebi binası', nameEn: 'Girls’ Teacher School building', year: 1854, event: LandmarkEvent.built, kind: LandmarkKind.civic),
    // Kaynak: Kültür Envanteri (Dereköy, Mudanya; yapım 1857).
    Landmark(id: 'derekoy-kilisesi', nameTr: 'Dereköy Kilisesi (Mudanya)', nameEn: 'Dereköy Church (Mudanya)', year: 1857, event: LandmarkEvent.built, kind: LandmarkKind.church),
    // Kaynak: Kültür Envanteri (Tırnovalı Hacı Ahmet, 1894; kitabe var).
    Landmark(id: 'selimiye-camii', nameTr: 'Selimiye Camii (Osmangazi)', nameEn: 'Selimiye Mosque (Osmangazi)', year: 1894, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    // Kaynak: Kültür Envanteri (1905, II. Abdülhamid); 16 Ara doğrulaması.
    Landmark(id: 'tophane-saat-kulesi', nameTr: 'Tophane Saat Kulesi', nameEn: 'Tophane Clock Tower', year: 1905, event: LandmarkEvent.built, kind: LandmarkKind.tower),
    // Kaynak: yapıdaki taş yazıt "Miridis Arhitekton 1909" (muhasebenews, Bursa rehberleri); EN Vikipedi 1909-1912 der.
    Landmark(id: 'tirilye-tas-mektep', nameTr: 'Tirilye Taş Mektep', nameEn: 'Tirilye Stone School', year: 1909, event: LandmarkEvent.built, kind: LandmarkKind.civic),
    // Kaynak: Bursa Hakimiyet (1931'de açılan atlı anıt); 16 Ara doğrulaması.
    Landmark(id: 'heykel-ataturk-aniti', nameTr: 'Heykel’deki Atatürk Anıtı', nameEn: 'Atatürk Monument at Heykel', year: 1931, event: LandmarkEvent.opened, kind: LandmarkKind.monument),
    // Kaynak: 16 Ara doğrulaması; EN Vikipedi Bursa zaman çizelgesi (1932).
    Landmark(id: 'tayyare', nameTr: 'Tayyare Kültür Merkezi', nameEn: 'Tayyare Culture Centre', year: 1932, event: LandmarkEvent.opened, kind: LandmarkKind.culture),
    // Kaynak: TR Vikipedi (1935, Atatürk'ün direktifiyle), NTV (1935'te hizmete başladı).
    Landmark(id: 'celik-palas', nameTr: 'Çelik Palas Oteli', nameEn: 'Çelik Palas Hotel', year: 1935, event: LandmarkEvent.opened, kind: LandmarkKind.civic),
    // Kaynak: Kültür Envanteri (Yenişehir, yapım 1936, Cumhuriyet dönemi).
    Landmark(id: 'yenisehir-saat-kulesi', nameTr: 'Yenişehir Saat Kulesi', nameEn: 'Yenişehir Clock Tower', year: 1936, event: LandmarkEvent.built, kind: LandmarkKind.tower),
    // Kaynak: Kültür Portalı ve turkishmuseums.com (1937'de müze olarak açıldı).
    Landmark(id: 'mutareke-evi', nameTr: 'Mudanya Mütareke Evi Müzesi', nameEn: 'Mudanya Armistice House Museum', year: 1937, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: Atatürk Ansiklopedisi (açılış 2 Şubat 1938); 16 Ara doğrulaması.
    Landmark(id: 'merinos-fabrikasi', nameTr: 'Merinos Fabrikası', nameEn: 'Merinos Factory', year: 1938, event: LandmarkEvent.opened, kind: LandmarkKind.factory),
    // Kaynak: 16 Ara doğrulaması (dosya başındaki kaynaklar).
    Landmark(id: 'kulturpark', nameTr: 'Kültürpark', nameEn: 'Kültürpark', year: 1955, event: LandmarkEvent.opened, kind: LandmarkKind.park),
    // Kaynak: 16 Ara doğrulaması (Tarım ve Orman Bakanlığı, milli park ilanı).
    Landmark(id: 'uludag-milli-parki', nameTr: 'Uludağ Milli Parkı', nameEn: 'Uludağ National Park', year: 1961, event: LandmarkEvent.declared, kind: LandmarkKind.park),
    // Kaynak: Hürriyet Daily News (29 Ekim 1963'te açıldı); 16 Ara doğrulaması.
    Landmark(id: 'teleferik', nameTr: 'Bursa Teleferiği', nameEn: 'Bursa Cable Car', year: 1963, event: LandmarkEvent.opened, kind: LandmarkKind.cableCar),
    // Kaynak: Kültür Portalı (Umurbey, Gemlik; 26 Ağustos 1970'te müze olarak açıldı).
    Landmark(id: 'celal-bayar-muzesi', nameTr: 'Celal Bayar Müzesi (Gemlik)', nameEn: 'Celal Bayar Museum (Gemlik)', year: 1970, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: 16 Ara doğrulaması (işletmenin sayfası).
    Landmark(id: 'tofas-fabrikasi', nameTr: 'Tofaş Fabrikası', nameEn: 'Tofaş Car Plant', year: 1971, event: LandmarkEvent.opened, kind: LandmarkKind.factory),
    // Kaynak: 16 Ara doğrulaması; EN Vikipedi Bursa zaman çizelgesi (1972).
    Landmark(id: 'arkeoloji-muzesi', nameTr: 'Arkeoloji Müzesi’nin Kültürpark binası', nameEn: 'Archaeology Museum’s Kültürpark building', year: 1972, event: LandmarkEvent.opened, kind: LandmarkKind.museum),
    // Kaynak: 16 Ara doğrulaması; EN Vikipedi Bursa zaman çizelgesi (1973).
    Landmark(id: 'ataturk-evi', nameTr: 'Atatürk Evi Müzesi', nameEn: 'Atatürk House Museum', year: 1973, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: turkishmuseums.com (22 Kasım 1975'ten beri bu adla; medrese 1930'dan beri Bursa Müzesi'ydi), EN Vikipedi.
    Landmark(id: 'turk-islam-eserleri-muzesi', nameTr: 'Türk İslam Eserleri Müzesi', nameEn: 'Museum of Turkish and Islamic Arts', year: 1975, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: Kültür Portalı (1989'dan beri müze), EN Vikipedi ve VisitBursa (29 Mart 1989).
    Landmark(id: 'ormancilik-muzesi', nameTr: 'Ormancılık Müzesi', nameEn: 'Forestry Museum', year: 1989, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: Kültür Portalı (27 Aralık 1992'de "Yaşayan Müze" olarak açıldı).
    Landmark(id: 'husnu-zuber-evi', nameTr: 'Hüsnü Züber Evi', nameEn: 'Hüsnü Züber House', year: 1992, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: Kültür Portalı (kurulduğu 1998), Bursa Büyükşehir turizm sitesi (1998'de açıldı).
    Landmark(id: 'botanik-park', nameTr: 'Soğanlı Botanik Parkı', nameEn: 'Soğanlı Botanical Park', year: 1998, event: LandmarkEvent.opened, kind: LandmarkKind.park),
    // Kaynak: 16 Ara doğrulaması; EN Vikipedi Bursa zaman çizelgesi (2002).
    Landmark(id: 'bursaray', nameTr: 'Bursaray', nameEn: 'Bursaray light rail', year: 2002, event: LandmarkEvent.opened, kind: LandmarkKind.rail),
    // Kaynak: Kültür Portalı (2003'te açılan müze).
    Landmark(id: 'hunkar-kosku', nameTr: 'Hünkar Köşkü Müzesi', nameEn: 'Hünkar Pavilion Museum', year: 2003, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: Kültür Portalı (14 Şubat 2004'te ziyarete açıldı); 16 Ara doğrulaması.
    Landmark(id: 'kent-muzesi', nameTr: 'Kent Müzesi', nameEn: 'Bursa City Museum', year: 2004, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: VisitBursa (Büyükşehir, 2007'de müzeye dönüştürüldü); 16 Ara doğrulaması.
    Landmark(id: 'karagoz-muzesi', nameTr: 'Karagöz Müzesi', nameEn: 'Karagöz Museum', year: 2007, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: VisitBursa (10 Ocak 2009'da hizmete girdi), haberler.com (Ocak 2017'de "8. yıl").
    Landmark(id: 'inegol-kent-muzesi', nameTr: 'İnegöl Kent Müzesi', nameEn: 'İnegöl City Museum', year: 2009, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: 16 Ara doğrulaması (işletmenin sayfası).
    Landmark(id: 'merinos-akkm', nameTr: 'Merinos Atatürk Kongre Kültür Merkezi', nameEn: 'Merinos Atatürk Congress and Culture Centre', year: 2010, event: LandmarkEvent.opened, kind: LandmarkKind.culture),
    // Kaynak: EN Vikipedi "Trams in Bursa" (T3, 28 Mayıs 2011).
    Landmark(id: 'nostaljik-tramvay', nameTr: 'Nostaljik tramvay (T3)', nameEn: 'Heritage tram (T3)', year: 2011, event: LandmarkEvent.opened, kind: LandmarkKind.rail),
    // Kaynak: EN Vikipedi (7 Eylül 2012, müzenin kendi sayfasına dayanır), EN Vikipedi Bursa zaman çizelgesi.
    Landmark(id: 'enerji-muzesi', nameTr: 'Merinos Enerji Müzesi', nameEn: 'Merinos Energy Museum', year: 2012, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: EN Vikipedi "Trams in Bursa" (T1, 2013), DergiPark (2013 sonu işletmeye açıldı).
    Landmark(id: 't1-tramvay', nameTr: 'T1 tramvay hattı', nameEn: 'T1 tram line', year: 2013, event: LandmarkEvent.opened, kind: LandmarkKind.rail),
    // Kaynak: TÜBİTAK haberi (23 Ocak 2014, yeni bina hizmete açıldı); merkez 2012'de AKKM'de başlamıştı.
    Landmark(id: 'bilim-merkezi', nameTr: 'Bilim ve Teknoloji Merkezi binası', nameEn: 'Science and Technology Centre building', year: 2014, event: LandmarkEvent.opened, kind: LandmarkKind.culture),
    // Kaynak: Posta, Fanatik (21 Aralık 2015'te açıldı); 16 Ara doğrulaması.
    Landmark(id: 'timsah-arena', nameTr: 'Timsah Arena', nameEn: 'Timsah Arena stadium', year: 2015, event: LandmarkEvent.opened, kind: LandmarkKind.stadium),
    // Kaynak: Bursa Büyükşehir basın bülteni (14 Mart 2018 Tıp Bayramı'nda açıldı), haberler.com.
    Landmark(id: 'saglik-tarihi-muzesi', nameTr: 'Sağlık Tarihi Müzesi', nameEn: 'Health History Museum', year: 2018, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    // Kaynak: DHA (16 Temmuz 2019 hasta kabulü), NTV (4 Ağustos 2019 resmi açılış).
    Landmark(id: 'sehir-hastanesi', nameTr: 'Bursa Şehir Hastanesi', nameEn: 'Bursa City Hospital', year: 2019, event: LandmarkEvent.opened, kind: LandmarkKind.civic),
    // Kaynak: Kültür Portalı (2023'te ziyarete açıldı), İstiklal (2020'de başlandı, 14 Ocak 2023'te açıldı).
    Landmark(id: 'iznik-muzesi', nameTr: 'İznik Müzesi’nin yeni binası', nameEn: 'İznik Museum’s new building', year: 2023, event: LandmarkEvent.opened, kind: LandmarkKind.museum),
  ];
}

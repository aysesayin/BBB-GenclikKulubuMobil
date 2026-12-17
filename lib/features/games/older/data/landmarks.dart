/// Yılın ne anlattığı: kart yıl açılmadan da gösterir ("Kent Müzesi · müze olarak açılışı"), soru tek anlamlı olsun.
enum LandmarkEvent { built, opened, museum, declared }

/// Kartın ikonu.
enum LandmarkKind { mosque, han, tower, monument, culture, factory, park, cableCar, museum, rail, stadium }

/// Hangisi Daha Eski? kartı: Bursa yapısı ve yılı.
class Landmark {
  const Landmark({required this.id, required this.nameTr, required this.nameEn, required this.year, required this.event, required this.kind});

  final String id;
  final String nameTr;
  final String nameEn;
  final int year;
  final LandmarkEvent event;
  final LandmarkKind kind;

  String name(String locale) => locale == 'en' ? nameEn : nameTr;
}

/// Yıllar kaynaklardan tek tek doğrulandı (16 Ara 2026: İslâm Ansiklopedisi, Kültür Varlıkları, Tarım ve Orman
/// Bakanlığı, Atatürk Ansiklopedisi, işletmelerin kendi sayfaları). Yalnız kesin yılı olanlar ve her yıl bir kez:
/// yeniden yapılan ya da yalnız yüzyılı bilinen yapılar (Yeşil Cami 1419/1424, Irgandı Köprüsü, Emir Han, Bedesten,
/// Eski Kaplıca …) bilerek yok. Müzelerde yıl müze olarak açılış, parkta milli park ilanıdır.
abstract final class Landmarks {
  static const all = <Landmark>[
    Landmark(id: 'orhan-gazi-camii', nameTr: 'Orhan Gazi Camii', nameEn: 'Orhan Gazi Mosque', year: 1339, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    Landmark(id: 'hudavendigar-camii', nameTr: 'Hüdavendigar Camii', nameEn: 'Hüdavendigar (Murad I) Mosque', year: 1385, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    Landmark(id: 'yildirim-camii', nameTr: 'Yıldırım Bayezid Camii', nameEn: 'Yıldırım Bayezid Mosque', year: 1395, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    Landmark(id: 'ulu-cami', nameTr: 'Ulu Cami', nameEn: 'Grand Mosque (Ulu Cami)', year: 1399, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    Landmark(id: 'yesil-turbe', nameTr: 'Yeşil Türbe', nameEn: 'Green Tomb', year: 1421, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    Landmark(id: 'muradiye-camii', nameTr: 'Muradiye Camii', nameEn: 'Muradiye Mosque', year: 1426, event: LandmarkEvent.built, kind: LandmarkKind.mosque),
    Landmark(id: 'koza-han', nameTr: 'Koza Han', nameEn: 'Koza Han', year: 1491, event: LandmarkEvent.built, kind: LandmarkKind.han),
    Landmark(id: 'pirinc-han', nameTr: 'Pirinç Han', nameEn: 'Pirinç Han', year: 1508, event: LandmarkEvent.built, kind: LandmarkKind.han),
    Landmark(id: 'tophane-saat-kulesi', nameTr: 'Tophane Saat Kulesi', nameEn: 'Tophane Clock Tower', year: 1905, event: LandmarkEvent.built, kind: LandmarkKind.tower),
    Landmark(id: 'heykel-ataturk-aniti', nameTr: 'Heykel’deki Atatürk Anıtı', nameEn: 'Atatürk Monument at Heykel', year: 1931, event: LandmarkEvent.opened, kind: LandmarkKind.monument),
    Landmark(id: 'tayyare', nameTr: 'Tayyare Kültür Merkezi', nameEn: 'Tayyare Culture Centre', year: 1932, event: LandmarkEvent.opened, kind: LandmarkKind.culture),
    Landmark(id: 'merinos-fabrikasi', nameTr: 'Merinos Fabrikası', nameEn: 'Merinos Factory', year: 1938, event: LandmarkEvent.opened, kind: LandmarkKind.factory),
    Landmark(id: 'kulturpark', nameTr: 'Kültürpark', nameEn: 'Kültürpark', year: 1955, event: LandmarkEvent.opened, kind: LandmarkKind.park),
    Landmark(id: 'uludag-milli-parki', nameTr: 'Uludağ Milli Parkı', nameEn: 'Uludağ National Park', year: 1961, event: LandmarkEvent.declared, kind: LandmarkKind.park),
    Landmark(id: 'teleferik', nameTr: 'Bursa Teleferiği', nameEn: 'Bursa Cable Car', year: 1963, event: LandmarkEvent.opened, kind: LandmarkKind.cableCar),
    Landmark(id: 'tofas-fabrikasi', nameTr: 'Tofaş Fabrikası', nameEn: 'Tofaş Car Plant', year: 1971, event: LandmarkEvent.opened, kind: LandmarkKind.factory),
    Landmark(id: 'arkeoloji-muzesi', nameTr: 'Arkeoloji Müzesi’nin Kültürpark binası', nameEn: 'Archaeology Museum’s Kültürpark building', year: 1972, event: LandmarkEvent.opened, kind: LandmarkKind.museum),
    Landmark(id: 'ataturk-evi', nameTr: 'Atatürk Evi Müzesi', nameEn: 'Atatürk House Museum', year: 1973, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    Landmark(id: 'bursaray', nameTr: 'Bursaray', nameEn: 'Bursaray light rail', year: 2002, event: LandmarkEvent.opened, kind: LandmarkKind.rail),
    Landmark(id: 'kent-muzesi', nameTr: 'Kent Müzesi', nameEn: 'Bursa City Museum', year: 2004, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    Landmark(id: 'karagoz-muzesi', nameTr: 'Karagöz Müzesi', nameEn: 'Karagöz Museum', year: 2007, event: LandmarkEvent.museum, kind: LandmarkKind.museum),
    Landmark(id: 'merinos-akkm', nameTr: 'Merinos Atatürk Kongre Kültür Merkezi', nameEn: 'Merinos Atatürk Congress and Culture Centre', year: 2010, event: LandmarkEvent.opened, kind: LandmarkKind.culture),
    Landmark(id: 'timsah-arena', nameTr: 'Timsah Arena', nameEn: 'Timsah Arena stadium', year: 2015, event: LandmarkEvent.opened, kind: LandmarkKind.stadium),
  ];
}

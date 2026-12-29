import 'home_items.dart';

/// Keşfet sayfasının panelden yönetilen alanları (`GET mobil/kesfet` → `alanlar[].kod`).
enum HomeArea {
  strip('serit'),
  stories('hikayeler'),
  tasks('gorevler'),
  slider('slider'),
  shortcuts('kisayollar'),
  projects('projeler'),
  deals('firsatlar'),
  events('etkinlikler'),
  nearby('yakindakiler'),
  league('lig'),
  news('haberler'),
  image('gorsel');

  const HomeArea(this.code);

  /// Sunucudaki kod.
  final String code;
}

/// Keşfet düzeni: panelde seçilen sıra, açık/kapalı ve "kimler görür" (web `docs/entegrasyon/mobil-kesfet.md`).
/// Selam ve arama düzenin parçası değildir (hep çizilir). Panelde hiç kaydedilmediyse düzen yoktur ([parse] null):
/// sayfa uygulamanın kendi sırasıyla çizilir.
class HomeLayout {
  const HomeLayout._(this._areas, this._hiddenShortcuts);

  /// Sıralı alanlar; kapalı olan listede yoktur. Değer: kimler görür (null = herkes, true = üye, false = misafir).
  final List<(HomeArea, bool?)> _areas;

  /// Kapatılan kısayolların uygulamadaki kimlikleri (`app.*`).
  final Set<String> _hiddenShortcuts;

  /// Sunucudaki kısayol kodu → uygulamadaki kısayol kimliği.
  static const _shortcutIds = {
    'harita': 'app.map',
    'etkinlikler': 'app.events',
    'havuzlar': 'app.pools',
    'spor-okullari': 'app.sportsSchools',
    'tenis': 'app.tennis',
    'genclik-merkezleri': 'app.youthCenters',
    'oyunlar': 'app.games',
    'anketler': 'app.surveys',
  };

  /// Yanıt gövdesi → düzen. `alanlar` boşsa (panelde kaydedilmedi) ya da gövde okunamıyorsa null. Bilinmeyen kod
  /// atlanır, bilinmeyen `kimler` herkes sayılır; listede olmayan bilinen alan açık sayılıp sona eklenir.
  static HomeLayout? parse(Object? body) {
    if (body is! Map) return null;
    final rows = body['alanlar'];
    if (rows is! List || rows.isEmpty) return null;
    final byCode = {for (final a in HomeArea.values) a.code: a};
    final seen = <HomeArea>{};
    final areas = <(HomeArea, bool?)>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final area = byCode[row['kod']];
      if (area == null || !seen.add(area) || row['acik'] == false) continue;
      areas.add((
        area,
        switch (row['kimler']) {
          'UYE' => true,
          'MISAFIR' => false,
          _ => null,
        },
      ));
    }
    for (final area in HomeArea.values) {
      if (seen.add(area)) areas.add((area, null));
    }
    final hidden = <String>{};
    if (body['kisayollar'] case final List shortcuts) {
      for (final row in shortcuts) {
        if (row is Map && row['acik'] == false) {
          if (_shortcutIds[row['kod']] case final id?) hidden.add(id);
        }
      }
    }
    return HomeLayout._(areas, hidden);
  }

  /// [member] (giriş yapmış) ya da misafir için çizilecek alanlar, sırayla.
  List<HomeArea> areasFor({required bool member}) => [
    for (final (area, who) in _areas)
      if (who == null || who == member) area,
  ];

  /// Kapatılan kısayollar çıkarılmış liste.
  List<HomeShortcut> shortcutsOf(List<HomeShortcut> all) =>
      _hiddenShortcuts.isEmpty ? all : all.where((s) => !_hiddenShortcuts.contains(s.id)).toList();
}

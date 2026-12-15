import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/auth/interest_option.dart';
import '../interests_service.dart';

/// Canlı ilgi alanları: seçim hesapta saklanır (`profil/ilgi-alanlari`), cihazda tutulmaz. Kayıttan önce seçilen alanlar
/// bellekte bekler (`InterestsRepository.hold`) ve girişten hemen sonra yazılır (`saveHeld`).
///
/// Fırsatların "Önerilen" sıralaması (Keşfet "Sana Özel Fırsatlar") seçilen alanların kategorilerini öne alır.
///
/// - `GET profil/ilgi-alanlari` → `{kodlar, secenekler}` (profil › İlgi alanlarım)
/// - `PUT profil/ilgi-alanlari` `{kodlar}` → tam liste (boş liste temizler)
///
/// Seçenekler uygulama kataloğundan ([catalog]: ikon ve karo rengi; ad l10n'dan). Sunucu kodu ↔ katalog kimliği
/// [codes]; karşılığı olmayan sunucu kodu atlanır.
class LiveInterestsService extends InterestsService {
  LiveInterestsService(super.live) : _live = live;

  final DioClient _live;

  /// Uygulamadaki ilgi alanı kataloğu: kimlik, ikon ve karo rengi mock listesiyle (`/interests`) aynı.
  static const catalog = <InterestOption>[
    InterestOption(id: 'int-spor', label: '', icon: 'ball', tile: 3),
    InterestOption(id: 'int-muzik', label: '', icon: 'music'),
    InterestOption(id: 'int-teknoloji', label: '', icon: 'tech', tile: 4),
    InterestOption(id: 'int-doga', label: '', icon: 'tent', tile: 2),
    InterestOption(id: 'int-sanat', label: '', icon: 'art', tile: 6),
    InterestOption(id: 'int-kariyer', label: '', icon: 'career', tile: 5),
    InterestOption(id: 'int-oyun', label: '', icon: 'game'),
    InterestOption(id: 'int-yemek', label: '', icon: 'food', tile: 6),
    InterestOption(id: 'int-gezi', label: '', icon: 'travel', tile: 3),
    InterestOption(id: 'int-gonullu', label: '', icon: 'heart', tile: 2),
  ];

  /// Katalog kimliği → sunucu kodu (`IlgiAlaniKatalogu`).
  static const codes = <String, String>{
    'int-spor': 'SPOR',
    'int-muzik': 'MUZIK',
    'int-teknoloji': 'TEKNOLOJI',
    'int-doga': 'DOGA',
    'int-sanat': 'SANAT',
    'int-kariyer': 'KARIYER',
    'int-oyun': 'OYUN',
    'int-yemek': 'YEMEK',
    'int-gezi': 'GEZI',
    'int-gonullu': 'GONULLULUK',
  };

  @override
  Future<ApiResult<List<InterestOption>>> options() async => const Success(catalog);

  /// `GET profil/ilgi-alanlari` → `kodlar` katalog kimliklerine çevrilir (karşılığı olmayan kod atlanır). Uç sunucuda
  /// yokken (yayına çıkmadan) hata döner; profildeki satır o zaman çizilmez.
  @override
  Future<ApiResult<Set<String>>> mine() => _live.get(
        LiveEndpoints.profileInterests,
        parse: (d) => idsOf(((Json.map(d)['kodlar'] as List?) ?? const []).whereType<String>()),
        cacheKey: 'interests.mine',
      );

  @override
  Future<ApiResult<void>> save(List<String> ids) => _live.put(
        LiveEndpoints.profileInterests,
        body: {'kodlar': codesOf(ids)},
        parse: Json.ignore,
      );

  /// Katalog kimlikleri → sunucu kodları (katalogda olmayan atlanır).
  static List<String> codesOf(Iterable<String> ids) => [
    for (final id in ids) ?codes[id],
  ];

  /// Sunucu kodları → katalog kimlikleri (büyük/küçük harf duyarsız; katalogda olmayan atlanır).
  static Set<String> idsOf(Iterable<String> serverCodes) {
    final upper = {for (final c in serverCodes) c.trim().toUpperCase()};
    return {for (final e in codes.entries) if (upper.contains(e.value)) e.key};
  }
}

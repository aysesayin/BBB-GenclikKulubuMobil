import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/app/app_config.dart';
import '../app_service.dart';

/// Canlı sistem uç noktaları. Canlı API'de uzaktan yapılandırma (`/app/config`) yok → sabit varsayılan döner;
/// BUAN canlıda olmadığından bonuslar 0 (ekranlar 0'da bonus rozetini gizler). Yasal metinler
/// `GET onay-metinleri` (herkese açık, güncel yayınlanmış sürümler) içinden türüne göre seçilir.
class LiveAppService extends AppService {
  LiveAppService(super.live) : _live = live;

  final DioClient _live;

  /// Canlı varsayılanı: bakım yok, bonus yok.
  static const liveConfig = AppConfig(welcomeBonus: 0, onboardingBonus: 0);

  /// Uygulama yasal metin anahtarı → canlı `OnayTipi`.
  static const consentTypes = {
    'terms': 'KAYIT_SARTLARI',
    'privacy': 'GIZLILIK',
    'kvkk': 'KVKK',
    'consent': 'AYDINLATMA',
    'explicit-consent': 'AYDINLATMA',
    'health': 'SAGLIK_BEYANI',
  };

  /// `OnayTipi` sayısal da gelebilir (enum dönüştürücüsüz sunucu) → ada çevrilir.
  static const _typeByNumber = {1: 'KVKK', 2: 'AYDINLATMA', 3: 'GIZLILIK', 4: 'KAYIT_SARTLARI', 5: 'SAGLIK_BEYANI'};

  @override
  AppConfig get defaults => liveConfig;

  @override
  Future<ApiResult<AppConfig>> config() async => const Success(liveConfig);

  /// Metin henüz yayınlanmadıysa [UnavailableException] ("çok yakında").
  @override
  Future<ApiResult<String>> legalText(String key) async {
    final type = consentTypes[key];
    if (type == null) return const Failure(UnavailableException());
    final r = await _live.get(LiveEndpoints.consentTexts, parse: (d) => Json.list(d, (j) => j), cacheKey: 'legal.onay-metinleri');
    return switch (r) {
      Success(:final data) => _pick(data, type),
      Failure(:final error) => Failure(error),
    };
  }

  static ApiResult<String> _pick(List<Map<String, dynamic>> texts, String type) {
    String typeOf(Object? v) => v is num ? _typeByNumber[v.toInt()] ?? '' : '$v'.toUpperCase();
    final match = texts.where((t) => typeOf(t['tip']) == type).toList()
      ..sort((a, b) => ((b['surum'] as num?) ?? 0).compareTo((a['surum'] as num?) ?? 0));
    final body = match.isEmpty ? null : match.first['icerik'] as String?;
    return body == null || body.trim().isEmpty ? const Failure(UnavailableException()) : Success(body);
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/interceptors/logging_interceptor.dart';
import '../../../core/theme/app_icon_controller.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/utils/html_text.dart';
import '../../models/app/app_config.dart';
import '../../models/theme/theme_strip.dart';
import '../app_service.dart';

/// Canlı sistem uç noktaları. Canlı API'de uzaktan yapılandırma (`/app/config`) yok: en düşük sürüm, bakım ve
/// mağaza adresleri sitenin kökündeki statik `mobil/surum.json` dosyasından okunur ([ApiConfig.mobileVersionUrl]);
/// dosya yoksa / okunamazsa sabit varsayılan döner. BUAN canlıda olmadığından bonuslar 0 (ekranlar 0'da bonus
/// rozetini gizler). Yasal metinler `GET onay-metinleri` (herkese açık, güncel yayınlanmış sürümler) içinden
/// türüne göre seçilir.
class LiveAppService extends AppService {
  /// [remote]: sürüm dosyası istemcisi (testte sahte). Canlı API istemcisi bilerek kullanılmaz: dosya API altında
  /// değil ve API önleyicilerinin (oturum başlığı, istek öncesi jeton yenileme, 401'de oturumu kapatma) bu statik
  /// dosyada işi yok; ayrıca açılışı uzatmamak için kısa süre sınırı gerekir.
  LiveAppService(super.live, {Dio? remote}) : _live = live, _remote = remote ?? _versionClient();

  final DioClient _live;
  final Dio _remote;

  /// Canlı varsayılanı: bakım yok, bonus yok, en düşük sürüm yok (dosya okunamazsa hiçbir sürüm engellenmez).
  static const liveConfig = AppConfig(minVersion: '0.0.0', welcomeBonus: 0, onboardingBonus: 0);

  /// Sürüm dosyası için toplam süre sınırı: açılış bundan uzun beklemez.
  static const versionTimeout = Duration(seconds: 4);

  /// Uygulama yasal metin anahtarı → canlı `OnayTipi`. Panelde `KVKK` türü açık rıza metnidir ("KVKK açık rıza"),
  /// `AYDINLATMA` aydınlatma metni: tasarımdaki "KVKK Aydınlatma Metni" AYDINLATMA'dan, "Açık Rıza Metni" KVKK'dan okunur.
  static const consentTypes = {
    'terms': 'KAYIT_SARTLARI',
    'privacy': 'GIZLILIK',
    'kvkk': 'AYDINLATMA',
    'consent': 'KVKK',
    'explicit-consent': 'KVKK',
    'health': 'SAGLIK_BEYANI',
  };

  /// `OnayTipi` sayısal da gelebilir (enum dönüştürücüsüz sunucu) → ada çevrilir.
  static const _typeByNumber = {1: 'KVKK', 2: 'AYDINLATMA', 3: 'GIZLILIK', 4: 'KAYIT_SARTLARI', 5: 'SAGLIK_BEYANI'};

  static Dio _versionClient() =>
      Dio(BaseOptions(connectTimeout: versionTimeout, receiveTimeout: versionTimeout))
        ..interceptors.addAll([if (kDebugMode) LoggingInterceptor()]);

  @override
  AppConfig get defaults => liveConfig;

  /// `GET mobil/surum.json` → [fromVersionFile]. HER hata (404 — dosya henüz yayında değil —, zaman aşımı, ağ yok,
  /// bozuk JSON, yanlış tip) `Success(liveConfig)` döner: açılış engellenmez, [versionTimeout]'tan uzun sürmez.
  @override
  Future<ApiResult<AppConfig>> config() async {
    final cancel = CancelToken();
    final deadline = Timer(versionTimeout, cancel.cancel);
    try {
      final res = await _remote.get<Object?>(ApiConfig.mobileVersionUrl, cancelToken: cancel);
      return Success(fromVersionFile(res.data));
    } on Object {
      return const Success(liveConfig);
    } finally {
      deadline.cancel();
    }
  }

  /// Sözleşme (docs/canliya-gecis/mobil/surum.json):
  /// `{enDusukSurum, sonSurum, bakimda, bakimMesaji, magaza: {android, ios}}` (`sonSurum` isteğe bağlı). Eksik alan
  /// varsayılanda kalır, yanlış tip hata fırlatır (çağıran varsayılana döner). Boş bakım mesajı → null (ekran genel metni gösterir). Mağaza
  /// adresi bu platformunki ([platform], varsayılan [defaultTargetPlatform]); yalnız `https://` kabul edilir.
  static AppConfig fromVersionFile(Object? body, {TargetPlatform? platform}) {
    final json = Json.map(body is String ? jsonDecode(body) : body);
    final stores = Json.map(json['magaza'] ?? const <String, dynamic>{});
    final store = switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.android => stores['android'] as String?,
      TargetPlatform.iOS => stores['ios'] as String?,
      _ => null,
    }?.trim() ?? '';
    final message = (json['bakimMesaji'] as String?)?.trim() ?? '';
    return liveConfig.copyWith(
      minVersion: (json['enDusukSurum'] as String?)?.trim() ?? liveConfig.minVersion,
      latestVersion: (json['sonSurum'] as String?)?.trim() ?? '',
      maintenance: json['bakimda'] as bool? ?? false,
      maintenanceMessage: message.isEmpty ? null : message,
      storeUrl: store.startsWith('https://') ? store : '',
    );
  }

  /// "İptal ve iade koşulları" (`IPTAL_IADE`): kayıt metinlerinin listesinde yoktur, yasal sayfa ucundan okunur;
  /// yayında değilse [NotFoundException].
  static const refundPolicyKey = 'refund-policy';

  Future<ApiResult<String>> _refundPolicy() =>
      _live.get(LiveEndpoints.legalPage('IPTAL_IADE'), parse: (d) => '${Json.map(d)['icerik'] ?? ''}');

  /// Metin henüz yayınlanmadıysa [UnavailableException] ("çok yakında").
  @override
  Future<ApiResult<String>> legalText(String key) async {
    if (key == refundPolicyKey) return _refundPolicy();
    final type = consentTypes[key];
    if (type == null) return const Failure(UnavailableException());
    final r = await _live.get(LiveEndpoints.consentTexts, parse: (d) => Json.list(d, (j) => j), cacheKey: 'legal.onay-metinleri');
    return switch (r) {
      Success(:final data) => _pick(data, type),
      Failure(:final error) => Failure(error),
    };
  }

  /// Panel › Site içeriği › Tema (herkese açık `GET tema`). Sitenin uyguladığı `cssDegiskenleri`nden ana / ikincil /
  /// vurgu dolguları (`--c-primary`, `--c-secondary`, `--c-cta`) okunur: sunucu bunları biçim ve kontrast için
  /// doğrulamıştır. Panelde varsayılanda kalan renk yanıtta yoktur → uygulamanın kendi tonu.
  @override
  Future<ApiResult<BrandColors>> siteTheme() => _live.get(LiveEndpoints.siteTheme, parse: siteThemeFrom);

  static BrandColors siteThemeFrom(Object? body) {
    final vars = Json.map(Json.map(body)['cssDegiskenleri'] ?? const <String, dynamic>{});
    return BrandColors.fromHex(primary: vars['--c-primary'], secondary: vars['--c-secondary'], accent: vars['--c-cta']);
  }

  /// Panel › Site içeriği › Tema › Uygulama ikonu: `GET tema` › `uygulamaIkonu`. Renklerle aynı anda istenir, ağa tek
  /// istek çıkar (DioClient eş zamanlı GET'leri birleştirir).
  @override
  Future<ApiResult<AppIconChoice>> siteAppIcon() => _live.get(LiveEndpoints.siteTheme, parse: siteAppIconFrom);

  /// Alan yoksa (sunucu eski) ya da bu sürümün tanımadığı bir ikonsa normal ikon.
  static AppIconChoice siteAppIconFrom(Object? body) =>
      AppIconChoice.byCode(Json.map(body)['uygulamaIkonu']) ?? AppIconChoice.standard;

  /// Etkin temanın şeridi: `GET tema` › `hazirTema` (renklerle aynı istek). Tema yoksa null.
  @override
  Future<ApiResult<ThemeStrip?>> siteThemeStrip() => _live.get(LiveEndpoints.siteTheme, parse: ThemeStrip.parse);

  static ApiResult<String> _pick(List<Map<String, dynamic>> texts, String type) {
    String typeOf(Object? v) => v is num ? _typeByNumber[v.toInt()] ?? '' : '$v'.toUpperCase();
    final match = texts.where((t) => typeOf(t['tip']) == type).toList()
      ..sort((a, b) => ((b['surum'] as num?) ?? 0).compareTo((a['surum'] as num?) ?? 0));
    final body = match.isEmpty ? null : match.first['icerik'] as String?;
    // `icerik` temizlenmiş HTML: `<p></p>` gibi görünür metinsiz gövde de yayınlanmamış sayılır.
    final text = HtmlText.orNull(body);
    return text == null ? const Failure(UnavailableException()) : Success(text);
  }
}

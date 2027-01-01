import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/html_text.dart';
import '../../../core/utils/server_time.dart';
import '../../models/profile/consent.dart';
import '../consent_service.dart';
import 'mappers/content_mappers.dart';

/// Canlı: `GET/POST profil/onaylar` ve `GET dosya/{belgeId}?goruntule=` → `IndirmeYaniti {url}`. Kurum bazlı hukuki
/// metinler (proje kararı 0015): başvurudan açılınca `?programId=` o programın kurumunun setini okur ve onayı o sete
/// yazar; kurumu olan programa kayıt yalnız o setin onayını ister (`sepet.onay_eksik` + `eksikTipler`).
/// Antrenman kaydı onayında (GK-038) program yoktur: `?kurumId=` aidatın gelir sahibi kurumunun setini okur ve yazar.
/// Onay durumu önbelleğe yazılmaz: eski "onaylı" bilgisi başvuruyu sunucu reddine götürürdü.
class LiveConsentService extends ConsentService {
  const LiveConsentService(this._live);

  final DioClient _live;

  @override
  Future<ApiResult<List<ConsentStatus>>> consents({String? programId, String? institutionId}) =>
      _live.get(LiveEndpoints.consents, query: _set(programId, institutionId), parse: (d) => Json.list(d, status));

  @override
  Future<ApiResult<ConsentApproveResult>> approve(List<String> textIds, {String? programId, String? institutionId}) => _live.post(
    LiveEndpoints.consents,
    query: _set(programId, institutionId),
    body: {'onayMetniIdler': textIds},
    parse: (d) {
      final j = Json.map(d);
      return ConsentApproveResult(
        newCount: (j['yeniOnaySayisi'] as num?)?.toInt() ?? 0,
      );
    },
  );

  /// 404 `dosya.erisilemez`: belge yok ya da kişinin değil (sunucu ikisini ayırmaz). Adres dışarıda (telefonun
  /// görüntüleyicisinde) açılır: yalnız `https://` kabul edilir (BU'AN fotoğraf önizlemesiyle aynı kural); başka şema
  /// (`http:`, `file:`, `intent:` …) gelirse belge açılmaz.
  @override
  Future<ApiResult<Uri>> documentUrl(String documentId, {bool inline = true}) async {
    final r = await _live.get(
      LiveEndpoints.file(documentId),
      query: {if (inline) 'goruntule': true},
      parse: (d) => Uri.tryParse(ContentMappers.str(Json.map(d)['url'])),
    );
    return switch (r) {
      Success(:final data?) when data.scheme == 'https' && data.host.isNotEmpty => Success(data),
      Success() => const Failure(ParseException('url yok')),
      Failure(:final error) => Failure(error),
    };
  }

  /// Site `onayEkraniAdresi` ile aynı öncelik: program varsa `programId`, yoksa `kurumId`, ikisi de yoksa genel set.
  static Map<String, dynamic>? _set(String? programId, String? institutionId) {
    if (programId != null && programId.isNotEmpty) return {'programId': programId};
    if (institutionId != null && institutionId.isNotEmpty) return {'kurumId': institutionId};
    return null;
  }

  static ConsentStatus status(Map<String, dynamic> j) {
    final textId = ContentMappers.str(j['metinId']);
    // `icerik` temizlenmiş HTML (backend 0.44.0; eski düz kayıt `<p>` ile); görünür metni yoksa null.
    final title = ContentMappers.str(j['baslik']).trim(), content = HtmlText.orNull(j['icerik']) ?? '';
    return ConsentStatus(
      type: type(ContentMappers.str(j['tip'])),
      current: j['guncelMi'] == true,
      textId: textId.isEmpty ? null : textId,
      title: title.isEmpty ? null : title,
      content: content.isEmpty ? null : content,
      approvedAt: parseAn(j['onayTarihi']),
    );
  }

  /// `OnayTipi`; sunucu adı döner, sayı gelirse de (1–5) tanınır.
  static ConsentType type(String v) => switch (v.toUpperCase()) {
    'KVKK' || '1' => ConsentType.kvkk,
    'AYDINLATMA' || '2' => ConsentType.disclosure,
    'GIZLILIK' || '3' => ConsentType.privacy,
    'KAYIT_SARTLARI' || '4' => ConsentType.registrationTerms,
    'SAGLIK_BEYANI' || '5' => ConsentType.healthDeclaration,
    _ => ConsentType.unknown,
  };
}

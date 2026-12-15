import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';

/// Canlı belge yükleme sözleşmesi (DosyaController), üç adım:
/// 1. `POST dosya/yukle {dosyaAdi, mimeTipi, boyut, varlikTipi, varlikId?, cocukId?, belgeTipi?, gecerlilikBitis?}` →
///    `{basarili, belgeId, yuklemeUrl}`
/// 2. Dosya gövdesi imzalı [yuklemeUrl]'e `PUT` ile (nesne deposu; Authorization başlığı GÖNDERİLMEZ)
/// 3. `POST dosya/{belgeId}/tamamla` → `{basarili, belge}`
/// Dosya uçlarının hata gövdesi `{kod, mesaj}`'dır (ProblemDetails değil); kod yine [AppException.code]'a düşer.
class LiveDocumentUploader {
  LiveDocumentUploader(
    this._live, {
    Dio? storage,
    this.completeRetryDelay = const Duration(seconds: 2),
    this.busyRetryDelay = const Duration(seconds: 5),
  }) : _storage = storage ?? Dio();

  final DioClient _live;

  /// [uploadBytes]'ta `tamamla` geçici hatayla düşerse aynı belgeyle yeniden denemeden önceki kısa bekleme.
  final Duration completeRetryDelay;

  /// 503 [busyQueueCode] (fotoğraf sırası dolu) sonrası bekleme: sunucunun `Retry-After`'ı (5 sn).
  final Duration busyRetryDelay;

  /// İmzalı depo adresine ham PUT için ayrı istemci (bearer sızmasın diye canlı Dio kullanılmaz).
  final Dio _storage;

  /// Başarıda `belgeId` döner. [entityType]: BelgeVarlikTipi (VATANDAS, COCUK, KAYIT, TELAFI_TALEBI, INDIRIM, TICKET).
  /// [documentType]: kriterlerin aradığı `belgeTipi` (ör. `VELI_IZIN_BELGESI`); [validUntil]: `gecerlilikBitis`.
  Future<ApiResult<String>> upload({
    required String path,
    required String fileName,
    required String entityType,
    String? entityId,
    String? childId,
    String? documentType,
    DateTime? validUntil,
  }) async {
    final file = File(path);
    final size = await file.length();
    final mime = mimeOf(fileName);
    return _upload(
      start: {
        'dosyaAdi': fileName,
        'mimeTipi': mime,
        'boyut': size,
        'varlikTipi': entityType,
        'varlikId': ?entityId,
        'cocukId': ?childId,
        'belgeTipi': ?documentType,
        if (validUntil != null) 'gecerlilikBitis': isoDate(validUntil),
      },
      body: file.openRead,
      mime: mime,
      size: size,
    );
  }

  /// Bellekteki baytlar (ör. kameradan alınan fotoğraf) aynı üç adımla. BU'AN fotoğrafı ([buanPhoto]) için yalnız
  /// `dosyaAdi`, `mimeTipi`, `boyut`, `varlikTipi` gider: `cocukId`, `varlikId`, `belgeTipi`, `gecerlilikBitis`
  /// gönderilmez (sunucu 400 `dosya.gecersiz` döner). Yalnız jpeg/png/webp; en çok [maxBytes].
  ///
  /// `tamamla` (sunucu fotoğrafı yeniden kodlar) geçici hatayla düşerse ([completeRetryable]: ağ, 5xx, 503
  /// [busyQueueCode] fotoğraf sırası dolu, 409 [inProgressCode] aynı belge işleniyor) kısa beklenip ([completeRetryDelay];
  /// sıra doluysa [busyRetryDelay]) **aynı belgeyle** bir kez yeniden denenir; yeni yükleme açılmaz. Yeniden denemede
  /// [alreadyCompletedCode] gelirse ilk istek sunucuda bitmiştir: belge kimliği döner (belge reddedildiyse gönderim
  /// `buan.belge_gecersiz` alır, fotoğraf yeniden yüklenir).
  Future<ApiResult<String>> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    required String mime,
    required String entityType,
  }) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      return Future.value(const Failure(ValidationException(code: 'dosya.gecersiz')));
    }
    return _upload(
      start: {'dosyaAdi': fileName, 'mimeTipi': mime, 'boyut': bytes.length, 'varlikTipi': entityType},
      body: () => Stream.value(bytes),
      mime: mime,
      size: bytes.length,
      retryComplete: true,
    );
  }

  /// `tamamla`: belge artık yükleme aşamasında değil (tamamlandı ya da reddedildi; 400).
  static const alreadyCompletedCode = 'dosya.zaten_tamamlandi';

  /// `tamamla` 409: aynı belge için başka bir tamamlama sürüyor (sunucu `BelgeHataKodlari.TamamlamaSuruyor`); sonucu
  /// beklenip yeniden denenir.
  static const inProgressCode = 'dosya.tamamlama_suruyor';

  /// `tamamla` 503: fotoğraf işleme sırası dolu, belge ve nesne dokunulmadan kaldı (`BelgeHataKodlari.Mesgul`,
  /// `Retry-After: 5`).
  static const busyQueueCode = 'dosya.mesgul';

  /// `tamamla` aynı belgeyle yeniden denenebilir mi: sonuç belirsiz (ağ, zaman aşımı) ya da sunucu geçici olarak
  /// işleyemedi (5xx, 503 sıra dolu, 409 aynı belge işleniyor). Kod durum kodundan bağımsız da tanınır.
  static bool completeRetryable(AppException e) => switch (e) {
    NetworkException() || MaintenanceException() || ConflictException() => true,
    ServerException(:final statusCode) => (statusCode ?? 0) >= 500,
    _ => e.code == inProgressCode || e.code == busyQueueCode,
  };

  /// BU'AN Çek Kazan fotoğrafının belge varlık tipi (`BelgeVarlikTipi.BUAN_FOTOGRAF`).
  static const buanPhoto = 'BUAN_FOTOGRAF';

  /// Sunucu sınırı (`DosyaDogrulayici.AzamiBoyut`): 10 MB.
  static const maxBytes = 10 * 1024 * 1024;

  Future<ApiResult<String>> _upload({
    required Map<String, Object?> start,
    required Stream<List<int>> Function() body,
    required String mime,
    required int size,
    bool retryComplete = false,
  }) async {
    final started = await _live.post(LiveEndpoints.fileUpload, body: start, parse: Json.map);
    if (started case Failure(:final error)) return Failure(error);
    final s = started.dataOrNull!;
    final belgeId = s['belgeId'] as String?, url = s['yuklemeUrl'] as String?;
    if (s['basarili'] != true || belgeId == null || url == null) {
      return Failure(ValidationException(serverMessage: s['mesaj'] as String?, code: s['hataKodu'] as String?));
    }
    // Belge (kimlik, veli izni, fotoğraf) yalnız şifreli bağlantıyla gönderilir: imzalı adres https değilse yüklenmez.
    final target = Uri.tryParse(url);
    if (target == null || target.scheme != 'https' || target.host.isEmpty) {
      return const Failure(ParseException('yuklemeUrl https değil'));
    }

    try {
      await _storage.put<Object?>(
        url,
        data: body(),
        options: Options(headers: {Headers.contentTypeHeader: mime, Headers.contentLengthHeader: size}),
      );
    } on DioException catch (e) {
      return Failure(AppException.fromDio(e));
    }

    final done = await _complete(belgeId);
    if (!retryComplete || done is Success || !completeRetryable(done.errorOrNull!)) return done;
    await Future<void>.delayed(done.errorOrNull!.code == busyQueueCode ? busyRetryDelay : completeRetryDelay);
    final again = await _complete(belgeId);
    // İlk istek sunucuda bitmiş (yanıt kayboldu ya da eş zamanlı işlem sonuçlandı): belge kimliği döner; belge
    // reddedildiyse bağlama adımı bunu söyler.
    if (again case Failure(:final error) when error.code == alreadyCompletedCode) return Success(belgeId);
    return again;
  }

  Future<ApiResult<String>> _complete(String belgeId) async {
    final done = await _live.post(LiveEndpoints.fileComplete(belgeId), parse: Json.map);
    if (done case Failure(:final error)) return Failure(error);
    final d = done.dataOrNull!;
    if (d['basarili'] != true) {
      return Failure(ValidationException(serverMessage: d['mesaj'] as String?, code: d['hataKodu'] as String?));
    }
    return Success(belgeId);
  }

  /// `DateOnly` biçimi (`yyyy-MM-dd`).
  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// İlk baytlardan görsel türü (sunucu da baytlardan doğrular): JPEG, PNG ya da WebP; başka bir şeyse (HEIC, GIF …)
  /// null. BU'AN fotoğrafı yalnız bu üç türde kabul edilir.
  static String? sniffImageMime(List<int> b) {
    bool at(int offset, List<int> sig) => b.length >= offset + sig.length && [for (var i = 0; i < sig.length; i++) b[offset + i] == sig[i]].every((x) => x);
    if (at(0, const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return 'image/png';
    if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return 'image/webp';
    return null;
  }

  /// [sniffImageMime] türünün dosya uzantısı.
  static String extensionOf(String mime) => switch (mime) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };

  /// Uzantıdan MIME: sunucu `DosyaDogrulayici` pdf/jpg/png/webp kabul eder (en çok 10 MB).
  static String mimeOf(String fileName) {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'heic' => 'image/heic',
      'webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
  }
}

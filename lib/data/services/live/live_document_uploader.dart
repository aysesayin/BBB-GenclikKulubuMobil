import 'dart:io';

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
class LiveDocumentUploader {
  LiveDocumentUploader(this._live, {Dio? storage}) : _storage = storage ?? Dio();

  final DioClient _live;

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
    final start = await _live.post(
      LiveEndpoints.fileUpload,
      body: {
        'dosyaAdi': fileName,
        'mimeTipi': mime,
        'boyut': size,
        'varlikTipi': entityType,
        'varlikId': ?entityId,
        'cocukId': ?childId,
        'belgeTipi': ?documentType,
        if (validUntil != null) 'gecerlilikBitis': isoDate(validUntil),
      },
      parse: Json.map,
    );
    if (start case Failure(:final error)) return Failure(error);
    final s = start.dataOrNull!;
    final belgeId = s['belgeId'] as String?, url = s['yuklemeUrl'] as String?;
    if (s['basarili'] != true || belgeId == null || url == null) {
      return Failure(ValidationException(serverMessage: s['mesaj'] as String?, code: s['hataKodu'] as String?));
    }

    try {
      await _storage.put<Object?>(
        url,
        data: file.openRead(),
        options: Options(headers: {Headers.contentTypeHeader: mime, Headers.contentLengthHeader: size}),
      );
    } on DioException catch (e) {
      return Failure(AppException.fromDio(e));
    }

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

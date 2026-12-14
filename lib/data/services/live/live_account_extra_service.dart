import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/account_extras.dart';
import 'live_contact_change_service.dart';

/// Profil ek uçları (yalnız canlı): karne, bağlı giriş yöntemleri ve Bursa Hesabı nitelik başvuruları.
///
/// Nitelik uçları oturumun refresh token'ını `X-Oturum-Token` header'ında ister (başvuru gövdesi merkezin
/// multipart'ıdır). `auth/*` access token'ı kendisi yenilemediği için önce oturumlu bir GET yapılır; 401
/// `oturum.gecersiz` (token bu arada döndü) bir kez güncel token'la tekrarlanır.
class LiveAccountExtraService {
  LiveAccountExtraService(this._live, {required Future<String?> Function() refreshToken, Future<Uint8List> Function(String path)? readFile})
    : _refreshToken = refreshToken,
      _readFile = readFile ?? ((path) => File(path).readAsBytes());

  final DioClient _live;
  final Future<String?> Function() _refreshToken;
  final Future<Uint8List> Function(String path) _readFile;

  static const sessionHeader = 'X-Oturum-Token';

  Future<ApiResult<ReportCard>> reportCard() => _live.get(LiveEndpoints.reportCard, parse: (d) => ReportCard.fromJson(Json.map(d)));

  Future<ApiResult<List<LoginLink>>> loginLinks() => _live.get(LiveEndpoints.loginLinks, parse: (d) => Json.list(d, LoginLink.fromJson));

  /// 422: son giriş yöntemi kaldırılamaz.
  Future<ApiResult<void>> removeLoginLink(String id) => _live.delete(LiveEndpoints.loginLink(id), parse: Json.ignore);

  Future<ApiResult<QualificationList>> qualifications({String? childId}) => _withSession(
    (token) => _live.get(
      LiveEndpoints.qualificationApplications,
      query: _childQuery(childId),
      headers: {sessionHeader: token},
      parse: (d) => QualificationList.fromJson(Json.map(d)),
    ),
  );

  /// Belgeli başvuru. Gövde [key]'den türeyen sabit sınırla elle kurulur: yanıt alınamayan gönderim aynı key ve bayt
  /// bayt aynı gövdeyle tekrarlanınca merkez aynı yanıtı döner (site `nitelik-basvuru.ts` ile aynı biçim).
  Future<ApiResult<String>> applyQualification({
    required String type,
    required Map<String, String> detail,
    required List<QualificationDocument> documents,
    required String key,
    String? childId,
  }) async {
    final files = <(String, String, Uint8List)>[];
    for (final (i, doc) in documents.indexed) {
      files.add(('belge-${i + 1}.${_extensionOf(doc.mime)}', doc.mime, await _readFile(doc.path)));
    }
    final boundary = boundaryFor(key);
    final body = multipartBody(boundary: boundary, type: type, detail: detail, files: files);
    return _withSession(
      (token) => _live.post(
        LiveEndpoints.qualificationApplications,
        query: _childQuery(childId),
        body: Stream.value(body),
        headers: {
          sessionHeader: token,
          Headers.contentTypeHeader: 'multipart/form-data; boundary=$boundary',
          Headers.contentLengthHeader: '${body.length}',
          'Idempotency-Key': key,
        },
        parse: (d) => d is Map ? (d['id'] ?? '').toString() : '',
      ),
    );
  }

  /// İncelemedeki başvuruyu geri çeker (409 `geri_cekilemez`: karar verilmiş).
  Future<ApiResult<void>> withdrawQualification(String id, {required String key, String? childId}) => _withSession(
    (token) => _live.delete(
      _withQuery(LiveEndpoints.qualificationApplication(id), _childQuery(childId)),
      headers: {sessionHeader: token, 'Idempotency-Key': key},
      parse: Json.ignore,
    ),
  );

  static Map<String, dynamic>? _childQuery(String? childId) => childId == null || childId.isEmpty ? null : {'cocukId': childId};

  /// `DioClient.delete` sorgu parametresi almaz.
  static String _withQuery(String path, Map<String, dynamic>? query) =>
      query == null ? path : Uri(path: path, queryParameters: query.map((k, v) => MapEntry(k, '$v'))).toString();

  static String boundaryFor(String key) => 'gk-nitelik-${key.replaceAll(RegExp('[^A-Za-z0-9]'), '')}';

  static String _extensionOf(String mime) => switch (mime) {
    'application/pdf' => 'pdf',
    'image/png' => 'png',
    _ => 'jpg',
  };

  /// `tur`, `ayrinti` (JSON), `acikRiza=true`, `belgeler` × N.
  static Uint8List multipartBody({
    required String boundary,
    required String type,
    required Map<String, String> detail,
    required List<(String name, String mime, Uint8List bytes)> files,
  }) {
    final out = BytesBuilder(copy: false);
    void text(String s) => out.add(utf8.encode(s));
    void field(String name, String value) => text('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n');
    field('tur', type);
    field('ayrinti', jsonEncode(detail));
    field('acikRiza', 'true');
    for (final (name, mime, bytes) in files) {
      text('--$boundary\r\nContent-Disposition: form-data; name="belgeler"; filename="$name"\r\nContent-Type: $mime\r\n\r\n');
      out.add(bytes);
      text('\r\n');
    }
    text('--$boundary--\r\n');
    return out.takeBytes();
  }

  Future<ApiResult<T>> _withSession<T>(Future<ApiResult<T>> Function(String token) call) async {
    for (var attempt = 0; ; attempt++) {
      await _live.get(LiveEndpoints.profile, parse: Json.ignore);
      final token = await _refreshToken();
      if (token == null || token.isEmpty) return const Failure(UnauthorizedException(code: LiveContactChangeService.staleSession));
      final result = await call(token);
      final stale = switch (result) {
        Failure(error: UnauthorizedException(code: LiveContactChangeService.staleSession)) => true,
        _ => false,
      };
      if (attempt == 0 && stale) continue;
      return result;
    }
  }
}

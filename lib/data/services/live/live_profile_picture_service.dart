import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/profile_picture.dart';
import '../profile_picture_service.dart';
import 'live_contact_change_service.dart';
import 'mappers/profile_picture_mappers.dart';

/// Canlı profil görseli: `auth/bursa-hesap/profil/gorsel*` (sözleşme `mobil-profil-gorseli.md`; site
/// `servisler/profilGorseli.ts` ile aynı uçlar). Görsel Bursa Hesabı'nda durur; uygulama yalnız Gençlik Kulübü'nü çağırır.
///
/// Her çağrı oturumun refresh token'ını `X-Oturum-Token` header'ında taşır (bu uçlar onu değiştirmez); yazanlar
/// çağıranın `Idempotency-Key`'ini de. `auth/*` access token'ı kendisi yenilemediği için önce oturumlu bir GET yapılır;
/// 401 `oturum.gecersiz` (token bu arada döndü) bir kez güncel token'la tekrarlanır. Dört uç da görselin son hâlini döner.
class LiveProfilePictureService extends ProfilePictureService {
  LiveProfilePictureService(super.live, {required Future<String?> Function() refreshToken, Future<Uint8List> Function(String path)? readFile})
    : _live = live,
      _refreshToken = refreshToken,
      _readFile = readFile ?? ((path) => File(path).readAsBytes());

  final DioClient _live;
  final Future<String?> Function() _refreshToken;
  final Future<Uint8List> Function(String path) _readFile;

  static const sessionHeader = 'X-Oturum-Token';
  static const idempotencyHeader = 'Idempotency-Key';

  static ProfilePicture _parse(Object? d) => ProfilePictureMappers.picture(Json.map(d));

  @override
  Future<ApiResult<ProfilePicture>> picture({String? childId}) => _withSession(
    (token) => _live.get(LiveEndpoints.profilePicture, query: _childQuery(childId), headers: {sessionHeader: token}, parse: _parse),
  );

  @override
  Future<ApiResult<ProfilePicture>> selectAvatar(String avatarId, {String? childId, required String key}) => _withSession(
    (token) => _live.put(
      LiveEndpoints.profilePictureAvatar,
      query: _childQuery(childId),
      body: {'avatarId': avatarId},
      headers: {sessionHeader: token, idempotencyHeader: key},
      parse: _parse,
    ),
  );

  /// Gövde [key]'den türeyen sabit sınırla elle kurulur: yanıt alınamayan gönderim aynı key ve bayt bayt aynı gövdeyle
  /// tekrarlanınca sunucu aynı yanıtı döner. Özgün dosya adı gönderilmez.
  @override
  Future<ApiResult<ProfilePicture>> uploadPhoto({required String path, required String mime, required String key}) async {
    final bytes = await _readFile(path);
    final boundary = boundaryFor(key);
    final body = multipartBody(boundary: boundary, mime: mime, bytes: bytes);
    return _withSession(
      (token) => _live.post(
        LiveEndpoints.profilePicturePhoto,
        body: Stream.value(body),
        headers: {
          sessionHeader: token,
          idempotencyHeader: key,
          Headers.contentTypeHeader: 'multipart/form-data; boundary=$boundary',
          Headers.contentLengthHeader: '${body.length}',
        },
        parse: _parse,
      ),
    );
  }

  @override
  Future<ApiResult<ProfilePicture>> remove({String? childId, required String key}) => _withSession(
    (token) => _live.delete(
      _withQuery(LiveEndpoints.profilePicture, _childQuery(childId)),
      headers: {sessionHeader: token, idempotencyHeader: key},
      parse: _parse,
    ),
  );

  static Map<String, dynamic>? _childQuery(String? childId) => childId == null || childId.isEmpty ? null : {'cocukId': childId};

  /// `DioClient.delete` sorgu parametresi almaz.
  static String _withQuery(String path, Map<String, dynamic>? query) =>
      query == null ? path : Uri(path: path, queryParameters: query.map((k, v) => MapEntry(k, '$v'))).toString();

  static String boundaryFor(String key) => 'gk-gorsel-${key.replaceAll(RegExp('[^A-Za-z0-9]'), '')}';

  /// Tek alan: `dosya` (`fotograf.<uzantı>`, [mime]).
  static Uint8List multipartBody({required String boundary, required String mime, required Uint8List bytes}) {
    final out = BytesBuilder(copy: false)
      ..add(
        utf8.encode(
          '--$boundary\r\nContent-Disposition: form-data; name="dosya"; filename="fotograf.${_extensionOf(mime)}"\r\n'
          'Content-Type: $mime\r\n\r\n',
        ),
      )
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--\r\n'));
    return out.takeBytes();
  }

  static String _extensionOf(String mime) => switch (mime) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };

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

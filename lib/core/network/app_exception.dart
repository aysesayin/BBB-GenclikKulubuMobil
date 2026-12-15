import 'package:dio/dio.dart';

/// Uygulama genelindeki hata tipleri. UI mesajı l10n'den seçilir ([kind]'a göre);
/// sunucu `message` gönderdiyse [serverMessage] öncelikli gösterilir.
sealed class AppException implements Exception {
  const AppException({this.serverMessage, this.fieldErrors = const {}, this.code, this.extras = const {}});

  final String? serverMessage;

  /// Canlı API makine kodu (RFC 9457 `kod`, ör. `otp.cok_sik_istek`); zarflı API'de null.
  final String? code;

  /// `errors: [{field, message}]` alanlarından türetilir (form doğrulama).
  final Map<String, String> fieldErrors;

  /// ProblemDetails'in standart dışı alanları (ör. `kalanDeneme`, `hataliKodlar`, `beklemeBitis`): ekran, sunucunun
  /// hatayla birlikte verdiği ayrıntıyı (kalan hak, hangi kod yanlış, bekleme bitişi) bununla gösterir.
  final Map<String, Object?> extras;

  /// Zarfın ve ProblemDetails'in kendi alanları; [extras]'a girmez.
  static const _standardKeys = {
    'type', 'title', 'status', 'detail', 'instance', 'kod', 'code', 'errors', 'message', 'mesaj', 'success', 'data',
    'correlationId', 'izlemeKimligi', 'traceId',
  };

  static AppException fromDio(DioException e) {
    final err = e.error;
    if (err is AppException) return err;
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError => const NetworkException(),
      DioExceptionType.cancel => const CancelledException(),
      _ => _fromResponse(e.response),
    };
  }

  static AppException _fromResponse(Response<dynamic>? r) {
    final data = r?.data;
    String? message;
    String? code;
    final fields = <String, String>{};
    final extras = <String, Object?>{};
    if (data is Map) {
      // Zarf: {message, errors:[{field,message}]} — ProblemDetails: {title, detail, kod, errors:{alan:[mesaj]}};
      // hız sınırı gövdesi {kod, mesaj}.
      message = [data['message'], data['title'], data['detail'], data['mesaj']].whereType<String>().firstOrNull;
      final rawCode = data['kod'];
      code = rawCode is String ? rawCode : null;
      for (final e in data.entries) {
        final key = e.key;
        if (key is String && !_standardKeys.contains(key)) extras[key] = e.value;
      }
      final errors = data['errors'];
      if (errors is List) {
        for (final item in errors.whereType<Map>()) {
          final f = item['field'], m = item['message'];
          if (f is String && m is String) fields[f] = m;
        }
      } else if (errors is Map) {
        for (final e in errors.entries) {
          final v = e.value;
          final m = v is List && v.isNotEmpty ? v.first : v;
          if (m is String) fields[e.key.toString()] = m;
        }
      }
    }
    return switch (r?.statusCode) {
      401 => UnauthorizedException(serverMessage: message, code: code, extras: extras),
      403 => ForbiddenException(serverMessage: message, code: code, extras: extras),
      404 => NotFoundException(serverMessage: message, code: code, extras: extras),
      409 => ConflictException(serverMessage: message, code: code, extras: extras),
      422 || 400 => ValidationException(serverMessage: message, fieldErrors: fields, code: code, extras: extras),
      429 => RateLimitException(serverMessage: message, code: code, extras: extras, retryAfterSeconds: _retryAfter(r, data)),
      503 => MaintenanceException(serverMessage: message, code: code, extras: extras),
      _ => ServerException(serverMessage: message, statusCode: r?.statusCode, code: code, extras: extras),
    };
  }

  /// 429: ProblemDetails `tekrarDeneSaniye` ya da `Retry-After` (saniye).
  static int? _retryAfter(Response<dynamic>? r, Object? data) {
    final v = data is Map ? data['tekrarDeneSaniye'] : null;
    if (v is num) return v.toInt();
    return int.tryParse(r?.headers.value('retry-after') ?? '');
  }
}

/// İnternet yok / zaman aşımı → çevrimdışı durumu.
final class NetworkException extends AppException {
  const NetworkException();
}

final class CancelledException extends AppException {
  const CancelledException();
}

/// Oturum yok veya süresi doldu → misafir duvarı / giriş.
final class UnauthorizedException extends AppException {
  const UnauthorizedException({super.serverMessage, super.code, super.extras});
}

/// Yaş sınırı, kota vb. iş kuralı reddi.
final class ForbiddenException extends AppException {
  const ForbiddenException({super.serverMessage, super.code, super.extras});
}

final class NotFoundException extends AppException {
  const NotFoundException({super.serverMessage, super.code, super.extras});
}

/// Stok bitti, kontenjan doldu, zaten alındı.
final class ConflictException extends AppException {
  const ConflictException({super.serverMessage, super.code, super.extras});
}

final class ValidationException extends AppException {
  const ValidationException({super.serverMessage, super.fieldErrors, super.code, super.extras});
}

final class RateLimitException extends AppException {
  const RateLimitException({super.serverMessage, super.code, super.extras, this.retryAfterSeconds});

  /// Kaç saniye sonra yeniden denenebilir (sunucu bildirdiyse).
  final int? retryAfterSeconds;
}

final class MaintenanceException extends AppException {
  const MaintenanceException({super.serverMessage, super.code, super.extras});
}

final class ServerException extends AppException {
  const ServerException({super.serverMessage, this.statusCode, super.code, super.extras});
  final int? statusCode;
}

/// Canlı sistemde karşılığı olmayan uç (`live.yok`). Canlı modda mock'a düşülmez; ekran bölümü çizmez ya da
/// geri döner (`LeaveWhenUnavailable`), tam sayfada genel hata ve "Tekrar dene" (`ErrorStateView`).
final class UnavailableException extends AppException {
  const UnavailableException() : super(code: liveUnavailableCode);

  static const liveUnavailableCode = 'live.yok';
}

/// Oturum cihazın güvenli deposuna yazılamadı (bozuk anahtar deposu vb.; depo bir kez temizlenip yeniden
/// denenmişti). Yeniden denemek, olmazsa uygulamayı yeniden kurmak gerekir.
final class StorageException extends AppException {
  const StorageException() : super(code: 'cihaz.guvenli_depo');
}

/// Yanıt beklenen biçimde değil (parse hatası).
final class ParseException extends AppException {
  const ParseException([this.cause]);
  final Object? cause;
}

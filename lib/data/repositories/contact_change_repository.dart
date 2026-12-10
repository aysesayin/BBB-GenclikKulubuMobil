import '../../core/network/api_result.dart';
import '../models/profile/contact_change.dart';
import '../services/live/live_contact_change_service.dart';

/// Canlı telefon/e-posta değişimi (Gençlik Kulübü API'si → Bursa Hesabı). Mock modda tasarım akışı
/// `ProfileRepository.updateContact/verifyContact` ile kalır; bu repository yalnız canlıda kullanılır.
abstract interface class ContactChangeRepository {
  Future<ApiResult<PhoneChangeStart>> startPhone(String newPhone, {required String key});

  Future<ApiResult<void>> completePhone({
    required String newPhone,
    required PhoneChangeStart start,
    required String oldCode,
    required String newCode,
    String? totp,
    required String key,
  });

  Future<ApiResult<EmailChangeStart>> startEmail({required String key});

  Future<ApiResult<EmailChangePending>> submitEmail({
    required String requestId,
    required String code,
    required String newEmail,
    String? totp,
    required String key,
  });

  Future<ApiResult<void>> verifyEmail(String code, {required String key});

  Future<ApiResult<void>> cancelEmail();
}

class ContactChangeRepositoryImpl implements ContactChangeRepository {
  ContactChangeRepositoryImpl(this._service);

  final LiveContactChangeService _service;

  @override
  Future<ApiResult<PhoneChangeStart>> startPhone(String newPhone, {required String key}) => _service.startPhone(newPhone, key: key);

  @override
  Future<ApiResult<void>> completePhone({
    required String newPhone,
    required PhoneChangeStart start,
    required String oldCode,
    required String newCode,
    String? totp,
    required String key,
  }) => _service.completePhone(newPhone: newPhone, start: start, oldCode: oldCode, newCode: newCode, totp: totp, key: key);

  @override
  Future<ApiResult<EmailChangeStart>> startEmail({required String key}) => _service.startEmail(key: key);

  @override
  Future<ApiResult<EmailChangePending>> submitEmail({
    required String requestId,
    required String code,
    required String newEmail,
    String? totp,
    required String key,
  }) => _service.submitEmail(requestId: requestId, code: code, newEmail: newEmail, totp: totp, key: key);

  @override
  Future<ApiResult<void>> verifyEmail(String code, {required String key}) => _service.verifyEmail(code, key: key);

  @override
  Future<ApiResult<void>> cancelEmail() => _service.cancelEmail();
}

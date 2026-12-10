import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../core/utils/validators.dart';

/// Formun yerine geçen durum: [reconnect] → oturumun Bursa Hesabı izni yetmiyor (yeniden giriş), [soon] → değişim
/// merkezde kapalı ("Yakında").
enum ContactBlock { reconnect, soon }

/// Hatanın gösterileceği alan (null → formun genel uyarısı).
enum ContactField { phone, email, code, oldCode, newCode, totp }

/// Oturumu uygulama içi pencerede yeniler (`reconnectBursaHesap`); null → yenilendi.
typedef ReconnectFn = Future<AppException?> Function();

/// `profil_degisim.*` hata kodları (sunucu `kod`).
abstract final class ContactChangeCodes {
  static const prefix = 'profil_degisim.';
  static const relogin = 'merkezi_kimlik.yeniden_giris';

  /// `profil_degisim.` öneki atılmış kod; başka kod ya da kodsuz hata → null.
  static String? reason(AppException e) {
    final code = e.code;
    return code != null && code.startsWith(prefix) ? code.substring(prefix.length) : null;
  }

  /// 422 `merkezi_kimlik.yeniden_giris` / `scope_yetersiz` → yeniden giriş; 401 ise GK oturumunun süresi dolmuştur
  /// (Bursa Hesabı izniyle ilgisi yok) → olağan hata metni.
  static ContactBlock? blockOf(AppException e) {
    final reason = ContactChangeCodes.reason(e);
    if (e.code == relogin || reason == 'scope_yetersiz') return ContactBlock.reconnect;
    if (reason == 'kapali') return ContactBlock.soon;
    return null;
  }

  /// Problem eki `kalanDeneme` (sayı ya da sayısal metin); yoksa null.
  static int? remainingTries(AppException e) => switch (e.extras['kalanDeneme']) {
    final num n => n.toInt(),
    final String t => int.tryParse(t),
    _ => null,
  };

  /// Problem eki `beklemeBitis` (UTC ISO); yoksa ya da okunamazsa null.
  static DateTime? waitUntil(AppException e) => switch (e.extras['beklemeBitis']) {
    final String t => DateTime.tryParse(t),
    _ => null,
  };

  /// Problem eki `hataliKodlar`: yanlış olan kod alanları (`eski`, `yeni`).
  static Set<String> wrongCodes(AppException e) => switch (e.extras['hataliKodlar']) {
    final List<Object?> list => list.whereType<String>().toSet(),
    _ => const {},
  };
}

/// Telefon ve e-posta değişimi ViewModel'lerinin ortak kısmı: meşguliyet, hata/engel, TOTP alanı, yeniden gönderme
/// süresi, `Idempotency-Key` ve yeniden giriş.
abstract class LiveContactFlow extends BaseViewModel {
  LiveContactFlow({required ReconnectFn reconnect, String Function()? keyFactory, DateTime Function()? now})
    : _reconnect = reconnect,
      _newKey = keyFactory ?? uuidV4,
      _now = now ?? DateTime.now;

  final ReconnectFn _reconnect;
  final String Function() _newKey;
  final DateTime Function() _now;

  bool _busy = false;
  bool get busy => _busy;

  AppException? _error;
  AppException? get error => _error;

  /// Sunucu hatasının yazılacağı alanlar; boş → genel uyarı.
  Set<ContactField> _errorFields = const {};
  Set<ContactField> get errorFields => _errorFields;

  ContactBlock? _block;
  ContactBlock? get block => _block;

  final Map<ContactField, ValidationIssue> _issues = {};
  ValidationIssue? issueOf(ContactField f) => _issues[f];

  bool _totpRequired = false;
  bool get totpRequired => _totpRequired;

  DateTime? _resendAt;

  /// Kodun yeniden istenebilmesine kalan saniye (0 → hemen).
  int resendIn() {
    final at = _resendAt;
    if (at == null) return 0;
    final left = at.difference(_now()).inMilliseconds;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  // Yanıtı gelmemiş (ağ hatası) gönderim aynı gövdeyle tekrarlanırsa aynı key gider; başka her durumda yenisi.
  String? _pendingKey;
  String? _pendingSignature;

  @protected
  void startResendTimer(int seconds) => _resendAt = seconds > 0 ? _now().add(Duration(seconds: seconds)) : null;

  @protected
  void requireTotp() => _totpRequired = true;

  @protected
  void resetFlow({bool keepError = false}) {
    if (!keepError) _error = null;
    _errorFields = const {};
    _issues.clear();
    _totpRequired = false;
    _resendAt = null;
  }

  /// Yerel doğrulama: sorun varsa alanlara yazar ve false döner.
  @protected
  bool validate(Map<ContactField, ValidationIssue?> checks) {
    _issues.clear();
    _error = null;
    _errorFields = const {};
    for (final MapEntry(:key, :value) in checks.entries) {
      if (value != null) _issues[key] = value;
    }
    if (_issues.isNotEmpty) notify();
    return _issues.isEmpty;
  }

  /// 4–10 hane (sitedeki `kodGecerli` ile aynı).
  static ValidationIssue? codeIssue(String digits) => RegExp(r'^\d{4,10}$').hasMatch(digits) ? null : ValidationIssue.otpLength;

  static String digitsOf(String raw) => raw.replaceAll(RegExp(r'\D'), '');

  /// İsteği çalıştırır; hata alanını [fieldOf] ile seçer. `null` → istek gönderilmedi (meşgul).
  @protected
  Future<ApiResult<T>?> send<T>(
    String signature,
    Future<ApiResult<T>> Function(String key) call, {
    Iterable<ContactField> Function(String? reason, AppException error)? fieldOf,
  }) async {
    if (_busy) return null;
    if (_pendingSignature != signature) _pendingKey = null;
    final key = _pendingKey ??= _newKey();
    _pendingSignature = signature;
    _busy = true;
    _error = null;
    _errorFields = const {};
    notify();
    final result = await call(key);
    _busy = false;
    if (result case Failure(:final error)) {
      if (error is! NetworkException) _pendingKey = null;
      _fail(error, fieldOf);
    } else {
      _pendingKey = null;
    }
    notify();
    return result;
  }

  void _fail(AppException e, Iterable<ContactField> Function(String? reason, AppException error)? fieldOf) {
    final block = ContactChangeCodes.blockOf(e);
    if (block != null) {
      _block = block;
      return;
    }
    final reason = ContactChangeCodes.reason(e);
    if (reason == 'totp_gerekli' || reason == 'totp_gecersiz') {
      _totpRequired = true;
      _errorFields = const {ContactField.totp};
    } else {
      _errorFields = {...?fieldOf?.call(reason, e)};
    }
    _error = e;
  }

  /// Yeniden giriş penceresi; true → oturum yenilendi, form kaldığı yerden sürer.
  Future<bool> reconnect() async {
    if (_busy) return false;
    _busy = true;
    notify();
    final error = await _reconnect();
    _busy = false;
    if (error == null) {
      _block = null;
      _error = null;
    } else if (error is! CancelledException) {
      _error = error;
      _errorFields = const {};
    }
    notify();
    return error == null;
  }
}

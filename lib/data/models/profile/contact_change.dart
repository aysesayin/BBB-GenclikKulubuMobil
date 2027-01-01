/// Telefon/e-posta değişimi (canlı, `auth/bursa-hesap/profil/*`): değişim Gençlik Kulübü API'si üzerinden Bursa
/// Hesabı'nda yapılır; uygulama hesap.bursa.bel.tr'ye gitmez.
library;

import '../../../core/utils/server_time.dart';

/// `POST telefon/degisim` yanıtı: şu anki ve yeni numaraya birer kod gitti.
class PhoneChangeStart {
  const PhoneChangeStart({
    required this.oldRequestId,
    required this.newRequestId,
    required this.oldMasked,
    required this.newMasked,
    this.resendSeconds = 0,
    this.totpRequired = false,
  });

  factory PhoneChangeStart.fromJson(Map<String, dynamic> j) => PhoneChangeStart(
    oldRequestId: _str(j['eskiTalepId']),
    newRequestId: _str(j['yeniTalepId']),
    oldMasked: _str(j['eskiMaskeli']),
    newMasked: _str(j['yeniMaskeli']),
    resendSeconds: _int(j['yenidenGonderSaniye']) ?? 0,
    totpRequired: j['totpGerekli'] == true,
  );

  final String oldRequestId, newRequestId, oldMasked, newMasked;
  final int resendSeconds;
  final bool totpRequired;
}

/// İlk e-posta kodunun gittiği kanal (kayıtlı telefon, yoksa doğrulanmış e-posta).
enum EmailCodeChannel { sms, email }

/// `POST eposta/degisim` yanıtı.
class EmailChangeStart {
  const EmailChangeStart({
    required this.requestId,
    required this.channel,
    this.maskedPhone = '',
    this.maskedEmail = '',
    this.resendSeconds = 0,
    this.totpRequired = false,
  });

  factory EmailChangeStart.fromJson(Map<String, dynamic> j) => EmailChangeStart(
    requestId: _str(j['dogrulamaTalebiId']),
    channel: j['kanal'] == 'eposta' ? EmailCodeChannel.email : EmailCodeChannel.sms,
    maskedPhone: _str(j['maskeliTelefon']),
    maskedEmail: _str(j['maskeliEposta']),
    resendSeconds: _int(j['yenidenGonderSaniye']) ?? 0,
    totpRequired: j['totpGerekli'] == true,
  );

  final String requestId, maskedPhone, maskedEmail;
  final EmailCodeChannel channel;
  final int resendSeconds;
  final bool totpRequired;

  /// Kodun gittiği maskeli hedef.
  String get target => channel == EmailCodeChannel.email ? maskedEmail : maskedPhone;
}

/// `POST eposta/degisim/tamamla` yanıtı: yeni adres bekleyende, adrese kod gitti.
class EmailChangePending {
  const EmailChangePending({required this.masked, this.expiresAt, this.remainingTries});

  factory EmailChangePending.fromJson(Map<String, dynamic> j) => EmailChangePending(
    masked: _str(j['maskeli']),
    expiresAt: parseAn(j['sonGecerlilik']),
    remainingTries: _int(j['kalanDeneme']),
  );

  final String masked;
  final DateTime? expiresAt;
  final int? remainingTries;
}

String _str(Object? v) => v is String ? v : (v?.toString() ?? '');

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

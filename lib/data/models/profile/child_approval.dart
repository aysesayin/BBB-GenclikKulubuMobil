import 'child_profile.dart';

// Çocuk ekleme veli onayı (hesap karar 0005, ortak karar 0057). Çocuk başka bir veliye bağlıysa ekleme
// `409 cocuk_ekleme.veli_onayi_gerekli` + maskeli `veliler` döner; isteyen veliyi seçip onay isteği açar, velinin
// verdiği kodu girer ya da velinin isteği kendi hesabından onaylamasını bekler. İstek Bursa Hesabı'nda yaşar (24 saat,
// iptal edilebilir); bir çocuğa en çok 4 veli bağlanır. Diğer taraf: veli, kendisine gelen istekleri onaylar/reddeder.

/// `409 cocuk_ekleme.veli_onayi_gerekli` yanıtındaki bağlı veli (maskeli; kimliği ve tam adı gelmez).
class ChildApprovalParent {
  const ChildApprovalParent({required this.selectionId, this.maskedName, this.phoneEnding, this.codeChannel});

  /// Merkezin opak, kısa ömürlü seçim kimliği (`secimKimligi`): yalnız bu veli + bu çocuk + bu isteyen için geçerli.
  final String selectionId;

  /// Ör. "Ay** Yı****"; yoksa null.
  final String? maskedName;

  /// Doğrulanmış telefonun son iki hanesi; yoksa null.
  final String? phoneEnding;

  /// `sms` | `eposta`; null → veliye kod gönderilemez, veli isteği yalnız kendi hesabından onaylar.
  final String? codeChannel;

  /// Problem gövdesindeki `veliler` eki (ProblemDetails uzantısı, `AppException.extras`). Seçim kimliği olmayan öğe
  /// atlanır; dizi değilse boş liste.
  static List<ChildApprovalParent> listFrom(Object? raw) {
    if (raw is! List) return const [];
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return [
      for (final item in raw.whereType<Map<dynamic, dynamic>>())
        if (text(item['secimKimligi']) case final id?)
          ChildApprovalParent(
            selectionId: id,
            maskedName: text(item['maskeliAd']),
            phoneEnding: text(item['telefonSonu']),
            codeChannel: text(item['kodKanali']),
          ),
    ];
  }
}

/// Onay isteğinin durumu (`bekliyor` | `onaylandi` | `reddedildi` | `suresi_doldu` | `iptal`).
enum ChildApprovalStatus { pending, approved, rejected, expired, cancelled }

/// İsteyenin gördüğü onay isteği (`CocukOnayIstegiDto`).
class ChildApprovalRequest {
  const ChildApprovalRequest({
    required this.id,
    required this.status,
    this.parentMaskedName,
    this.phoneEnding,
    this.codeChannel,
    this.expiresAt,
    this.codeSent = false,
    this.resendSeconds = defaultResendSeconds,
    this.profileId,
    this.children,
  });

  /// Sunucu süre bildirmezse yeniden gönderim beklemesi (site ile aynı).
  static const defaultResendSeconds = 60;

  final String id;
  final ChildApprovalStatus status;
  final String? parentMaskedName, phoneEnding;

  /// `sms` | `eposta`; null → kod girilemez, velinin hesabından onayı beklenir.
  final String? codeChannel;
  final DateTime? expiresAt;

  /// İstek açılırken veliye kod gitti mi.
  final bool codeSent;
  final int resendSeconds;

  /// Onaylandıysa ve liste eşitlendiyse eklenen çocuğun profili.
  final String? profileId;

  /// Onaylandıysa velinin güncel çocuk listesi; başka durumda null.
  final List<ChildProfile>? children;

  /// Eklenen çocuk (liste ve profil kimliği geldiyse).
  ChildProfile? get added {
    final id = profileId;
    return id == null ? null : children?.where((c) => c.id == id).firstOrNull;
  }
}

/// Kodun yeniden gönderimi (`MerkeziOnayKoduGonderimi`).
class ChildApprovalResend {
  const ChildApprovalResend({this.codeChannel, this.resendSeconds = ChildApprovalRequest.defaultResendSeconds});

  final String? codeChannel;
  final int resendSeconds;
}

/// Veliye gelen bekleyen onay isteği (`MerkeziGelenOnayIstegi`). İsteyen maskeli; çocuk velinin kendi çocuğudur.
class IncomingChildApproval {
  const IncomingChildApproval({required this.id, this.requesterMaskedName, required this.childName, this.createdAt, this.expiresAt});

  final String id;
  final String? requesterMaskedName;

  /// KVKK: çocuk listesindeki gibi soyad baş harfe indirilmiş ("Deniz S.").
  final String childName;
  final DateTime? createdAt, expiresAt;
}

/// Veli onayı hata kodları (sunucu `kod`). Kalan diğerleri `cocuk_ekleme.*` ile ortak (`zaten_bagli`, `veli_siniri`,
/// `cok_sik`, `scope_yetersiz` …).
abstract final class ChildApprovalCodes {
  /// Ekleme 409: bağlı başka veli var, onay gerekiyor (`veliler` eki).
  static const needed = 'cocuk_ekleme.veli_onayi_gerekli';
  static const selectionInvalid = 'cocuk_ekleme.secim_gecersiz';
  static const notFound = 'cocuk_ekleme.istek_bulunamadi';
  static const closed = 'cocuk_ekleme.istek_kapali';
  static const noCode = 'cocuk_ekleme.kod_yok';
  static const codeRequired = 'cocuk_ekleme.kod_gerekli';
  static const codeInvalid = 'cocuk_ekleme.kod_gecersiz';
  static const codeExpired = 'cocuk_ekleme.kod_suresi_doldu';
  static const triesExhausted = 'cocuk_ekleme.deneme_hakki_bitti';
  static const alreadyLinked = 'cocuk_ekleme.zaten_bagli';
  static const parentLimit = 'cocuk_ekleme.veli_siniri';

  /// Problem eki adları.
  static const parentsExtra = 'veliler';
  static const remainingTriesExtra = 'kalanDeneme';
}

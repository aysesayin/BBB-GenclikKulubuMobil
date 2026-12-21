import '../../../core/network/app_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';

/// "Kimin puanıyla?" (`hediyeler/{id}/al` + `cuzdanSahibiCocukId`) hata kodları (sözleşme `mobil-cocuk-profili.md` §6.5).
abstract final class GiftWalletCodes {
  /// 403: çocuk token'ı `cuzdanSahibiCocukId` yolladı.
  static const notSelectable = 'hediye.cuzdan_secilemez';

  /// 404: çocuk bu velinin değil ya da bağ kalktı; liste tazelenir.
  static const childNotFound = 'hediye.cocuk_bulunamadi';

  /// 422: çocuk Bursa Hesabı'na bağlı değil.
  static const childNoCentral = 'hediye.cocuk_merkez_hesabi_yok';

  /// 403: Bursa Hesabı ebeveyn bağını doğrulamadı.
  static const noPermission = 'hediye.cuzdan_yetkisi_yok';

  /// 503: özellik kapalı; seçim gizlenir, kendi puanıyla devam edilir.
  static const closed = 'hediye.cocuk_cuzdani_kapali';

  /// 422: seçili cüzdanın harcanabilir BU'AN'ı yetmiyor (son karar sunucuda).
  static const insufficient = 'hediye.yetersiz_bakiye';

  /// 409: aynı `Idempotency-Key` başka gövdeyle (cüzdan) geldi.
  static const keyConflict = 'hediye.idempotency_catisiyor';
}

/// Alım hatasının metni: bu kodlarda sitenin `hata.hediye.*` metinleri (yerelleştirilmiş), gerisi ortak hata metni.
String giftRedeemErrorMessage(AppLocalizations l, AppException e) => switch (e.code) {
  GiftWalletCodes.notSelectable => l.gwlErrorNotSelectable,
  GiftWalletCodes.childNotFound => l.gwlErrorChildNotFound,
  GiftWalletCodes.childNoCentral => l.gwlErrorChildNoCentral,
  GiftWalletCodes.noPermission => l.gwlErrorNoPermission,
  GiftWalletCodes.closed => l.gwlErrorClosed,
  GiftWalletCodes.insufficient => l.gwlErrorInsufficient,
  GiftWalletCodes.keyConflict => l.gwlErrorKeyConflict,
  _ => errorMessageFor(l, e),
};

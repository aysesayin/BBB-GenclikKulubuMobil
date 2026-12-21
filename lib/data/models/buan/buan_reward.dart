import 'package:freezed_annotation/freezed_annotation.dart';

part 'buan_reward.freezed.dart';
part 'buan_reward.g.dart';

enum BuanLimitPeriod { total, day, week, month }

/// Hediyenin teslim türü (canlı hediye pazarı `teslimTuru`): kargo (adres ister), elden (merkezden), kod.
enum GiftDelivery { cargo, inPerson, code }

/// Hediye talebinin durumu (canlı `Durum`, Bursa Hesabı'nın değerleri).
enum GiftStatus { received, preparing, shipped, readyForPickup, delivered, cancelled, unknown }

@freezed
abstract class BuanRewardCategory with _$BuanRewardCategory {
  const factory BuanRewardCategory({required String id, required String label}) = _BuanRewardCategory;

  factory BuanRewardCategory.fromJson(Map<String, dynamic> json) => _$BuanRewardCategoryFromJson(json);
}

/// Pazar ödülü. Fiyat, stok, kişi başı limit ve "ilk N kişi" panelden yönetilir.
@freezed
abstract class BuanReward with _$BuanReward {
  const BuanReward._();

  const factory BuanReward({
    required String id,
    required String title,
    @Default('') String description,
    required String categoryId,
    @Default('') String categoryLabel,
    required int price,

    /// Kalan stok (null → sınırsız / gösterilmez).
    int? stock,
    int? perPersonLimit,
    @JsonKey(unknownEnumValue: BuanLimitPeriod.total) @Default(BuanLimitPeriod.total) BuanLimitPeriod perPersonPeriod,

    /// "İlk 20 kişi" kampanyası ve kalan yer.
    int? firstN,
    int? firstNLeft,

    /// Kart üstü etiket ("Popüler", "Son 4").
    String? tag,
    @Default(false) bool featured,

    /// Hesaplanamayan özel limit metni ("Ayda 5 kişi").
    String? limitNote,
    @Default(1) int tile,

    /// İkon anahtarı (bkz. BuanIcons.reward).
    @Default('gift') String icon,
    @Default(<String>[]) List<String> rules,

    /// Takas sonrası gösterilecek kullanım talimatı.
    String? redeemInfo,

    /// Canlı hediye görseli (`gorselUrl`); yoksa karo ve ikon.
    String? imageUrl,

    /// Canlı teslim türü; mock ödüllerde null (kod gibi davranır).
    @JsonKey(unknownEnumValue: GiftDelivery.code) GiftDelivery? delivery,

    /// Canlı uygunluk nedeni (`stok_yok`, `limit_doldu`, `yetersiz_bakiye`); uygunsa null.
    String? blockReason,
  }) = _BuanReward;

  factory BuanReward.fromJson(Map<String, dynamic> json) => _$BuanRewardFromJson(json);

  /// Kalan adet: ilk-N kampanyasında kalan yer, yoksa stok.
  int? get remaining => firstN != null ? firstNLeft : stock;
  bool get soldOut => remaining != null && remaining! <= 0;

  /// Kişi sınırı dolmuş (canlı uygunluk).
  bool get limitReached => blockReason == 'limit_doldu';
}

/// `GET /buan/rewards` — kategoriler + ödüller.
@freezed
abstract class BuanMarket with _$BuanMarket {
  const factory BuanMarket({
    @Default(<BuanRewardCategory>[]) List<BuanRewardCategory> categories,
    @Default(<BuanReward>[]) List<BuanReward> items,
  }) = _BuanMarket;

  factory BuanMarket.fromJson(Map<String, dynamic> json) => _$BuanMarketFromJson(json);
}

/// `POST /buan/rewards/{id}/redeem` yanıtı.
@freezed
abstract class BuanRedeemResult with _$BuanRedeemResult {
  const factory BuanRedeemResult({
    required String code,
    String? info,

    /// Sunucunun hesapladığı yeni bakiye (yoksa istemci fiyattan hesaplar).
    int? balance,
    DateTime? expiresAt,

    /// Canlı hediye talebinin teslim türü; kodsuz (kargo, elden) talepte kod boş.
    @JsonKey(unknownEnumValue: GiftDelivery.code) GiftDelivery? delivery,
  }) = _BuanRedeemResult;

  factory BuanRedeemResult.fromJson(Map<String, dynamic> json) => _$BuanRedeemResultFromJson(json);
}

/// Kargo teslim adresi. Bursa Hesabı'na iletilir; cihazda saklanmaz, önbelleğe ve loga yazılmaz (json üretilmez).
class GiftAddress {
  const GiftAddress({
    required this.fullName,
    required this.phone,
    required this.address,
    required this.city,
    required this.district,
    this.postalCode = '',
  });

  final String fullName, phone, address, city, district, postalCode;

  bool get isComplete => [fullName, phone, address, city, district].every((s) => s.trim().isNotEmpty);

  /// `TeslimAdresiGovdesi`.
  Map<String, dynamic> toBody() => {
    'adSoyad': fullName.trim(),
    'telefon': phone.trim(),
    'acikAdres': address.trim(),
    'il': city.trim(),
    'ilce': district.trim(),
    if (postalCode.trim().isNotEmpty) 'postaKodu': postalCode.trim(),
  };

  @override
  String toString() => 'GiftAddress(gizli)';
}

/// Hediyelerim satırı (`GET hediyelerim`). Kod yalnız kod teslimde ve yalnız sahibine gelir.
@freezed
abstract class MyGift with _$MyGift {
  const factory MyGift({
    required String id,
    required String title,
    required int points,
    required DateTime createdAt,
    @JsonKey(unknownEnumValue: GiftDelivery.code) @Default(GiftDelivery.code) GiftDelivery delivery,
    @JsonKey(unknownEnumValue: GiftStatus.unknown) @Default(GiftStatus.unknown) GiftStatus status,
    String? code,
    String? carrier,
    String? trackingNo,
    int? refundedPoints,
  }) = _MyGift;

  factory MyGift.fromJson(Map<String, dynamic> json) => _$MyGiftFromJson(json);
}

@freezed
abstract class MyGiftsPage with _$MyGiftsPage {
  const factory MyGiftsPage({@Default(<MyGift>[]) List<MyGift> items, int? nextPage}) = _MyGiftsPage;

  factory MyGiftsPage.fromJson(Map<String, dynamic> json) => _$MyGiftsPageFromJson(json);
}

/// "Kimin puanıyla?" seçeneğinde velinin bağlı çocuğunun cüzdanı (`hediye-cuzdanlarim` `cocuklar[]`).
@immutable
class GiftChildWallet {
  const GiftChildWallet({required this.childId, required this.name, this.spendable, this.hasCentralAccount = false});

  final String childId, name;

  /// Bursa Hesabı'ndaki harcanabilir BU'AN; okunamadıysa ya da çocuk bağlı değilse null (bilinmiyor).
  final int? spendable;

  /// Çocuk Bursa Hesabı'na bağlı; değilse seçilemez (site listede hiç göstermez).
  final bool hasCentralAccount;

  @override
  bool operator ==(Object other) =>
      other is GiftChildWallet &&
      other.childId == childId &&
      other.name == name &&
      other.spendable == spendable &&
      other.hasCentralAccount == hasCentralAccount;

  @override
  int get hashCode => Object.hash(childId, name, spendable, hasCentralAccount);
}

/// `GET hediye-cuzdanlarim` (yalnız yetişkin): kendi bakiyesi ve bağlı çocuklarının cüzdanları.
@immutable
class GiftWallets {
  const GiftWallets({this.childWalletsOpen = false, this.ownSpendable, this.children = const []});

  /// Seçenek yok: özellik kapalı, çocuk yok ya da uç okunamadı.
  static const none = GiftWallets();

  /// Bursa Hesabı çocuk cüzdanını destekliyor (`cocukCuzdaniAcik`); kapalıyken [children] boştur.
  final bool childWalletsOpen;

  /// `kendi.harcanabilir`; bilinmiyorsa null.
  final int? ownSpendable;
  final List<GiftChildWallet> children;

  /// Seçilebilir çocuk cüzdanları (site `cocukCuzdanlari`): özellik açık ve çocuk Bursa Hesabı'na bağlı. Boşsa
  /// "Kimin puanıyla?" hiç gösterilmez.
  List<GiftChildWallet> get selectable =>
      childWalletsOpen ? [for (final c in children) if (c.hasCentralAccount) c] : const <GiftChildWallet>[];
}

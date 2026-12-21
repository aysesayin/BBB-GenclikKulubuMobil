import 'package:freezed_annotation/freezed_annotation.dart';

part 'buan_transaction.freezed.dart';
part 'buan_transaction.g.dart';

/// Geçmiş filtresi; sorguda `type=all|earn|spend`.
enum BuanTxFilter { all, earn, spend }

/// Hareketin durumu (canlı görev geçmişi, `TamamlamaDurumu`): yüklendi, yükleniyor, onay bekliyor, reddedildi,
/// yüklenemedi (panel yeniden dener).
enum BuanTxStatus { done, queued, pending, rejected, failed }

/// Puanın kaynağı (canlı `puanlarim` `kaynak`): BU'AN görevi, program tamamlama ödülü ya da bonus ([BuanBonusKind]).
enum BuanTxSource { buan, program, bonus }

/// Bonusun türü (canlı `bonusTuru`): giriş serisi, seviye, rozet, lig, fırsat kullanımı.
enum BuanBonusKind { streak, level, badge, league, opportunity }

/// Tek BUAN hareketi. [amount] işaretli: + kazanç, − harcama.
@freezed
abstract class BuanTransaction with _$BuanTransaction {
  const BuanTransaction._();

  const factory BuanTransaction({
    required String id,
    required String title,
    required int amount,
    required DateTime createdAt,
    @JsonKey(unknownEnumValue: BuanTxStatus.done) @Default(BuanTxStatus.done) BuanTxStatus status,

    /// Ret gerekçesi (canlı `retGerekcesi`).
    String? note,
    @JsonKey(unknownEnumValue: BuanTxSource.buan) @Default(BuanTxSource.buan) BuanTxSource source,

    /// Yalnız [BuanTxSource.bonus]; tanınmayan türde null ("Bonus").
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue) BuanBonusKind? bonusKind,

    /// Velinin çocuğu adına kayıt: puan çocuğun Bursa Hesabı'na yazılır, toplama girmez (canlı `cocukId`).
    @Default(false) bool forChild,
  }) = _BuanTransaction;

  factory BuanTransaction.fromJson(Map<String, dynamic> json) => _$BuanTransactionFromJson(json);

  bool get isEarn => amount >= 0;
}

@freezed
abstract class BuanMonthSummary with _$BuanMonthSummary {
  const factory BuanMonthSummary({required DateTime month, @Default(0) int earned, @Default(0) int spent}) = _BuanMonthSummary;

  factory BuanMonthSummary.fromJson(Map<String, dynamic> json) => _$BuanMonthSummaryFromJson(json);
}

/// Puanlarım (`GET puanlarim`): bu sistemde kazanılan puan hareketleri, en yeni önce. Toplam bakiye Bursa
/// Hesabı'nda; burada yalnız kişinin kendi yazılmış puanı ([earned]) ve onay/yazım bekleyen BU'AN puanı ([pending]).
@freezed
abstract class PointsPage with _$PointsPage {
  const factory PointsPage({
    @Default(<BuanTransaction>[]) List<BuanTransaction> items,
    @Default(0) int earned,
    @Default(0) int pending,

    /// Sonraki sayfa numarası; son sayfada null.
    int? nextPage,
  }) = _PointsPage;

  factory PointsPage.fromJson(Map<String, dynamic> json) => _$PointsPageFromJson(json);
}

/// `GET /buan/transactions?type=&cursor=` — imleçli sayfa.
@freezed
abstract class BuanTransactionPage with _$BuanTransactionPage {
  const factory BuanTransactionPage({
    @Default(<BuanTransaction>[]) List<BuanTransaction> items,
    String? nextCursor,

    /// Yalnız ilk sayfada: bu ayın kazanç / harcama toplamı.
    BuanMonthSummary? summary,
  }) = _BuanTransactionPage;

  factory BuanTransactionPage.fromJson(Map<String, dynamic> json) => _$BuanTransactionPageFromJson(json);
}

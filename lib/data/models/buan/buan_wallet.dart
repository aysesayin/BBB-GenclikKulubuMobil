import 'package:freezed_annotation/freezed_annotation.dart';

part 'buan_wallet.freezed.dart';
part 'buan_wallet.g.dart';

/// `GET /buan/wallet` — güncel BUAN bakiyesi.
@freezed
abstract class BuanWallet with _$BuanWallet {
  const factory BuanWallet({
    required int balance,

    /// Onay bekleyen (ör. davet doğrulaması) toplam BUAN.
    @Default(0) int pending,
  }) = _BuanWallet;

  factory BuanWallet.fromJson(Map<String, dynamic> json) => _$BuanWalletFromJson(json);
}

/// `GET /buan/level` — seviye ve sonraki seviyeye kalan puan. Seviye adları panelden.
@freezed
abstract class BuanLevel with _$BuanLevel {
  const factory BuanLevel({
    required int level,
    required String name,
    String? nextName,
    @Default(0) int pointsToNext,

    /// Tüm seviye yolundaki ilerleme (0–1); çubuk tüm seviyeleri kapsar.
    @Default(0) double progress,

    /// Çubuğun altındaki seviye adları (Çaylak … Bursa Elçisi).
    @Default(<String>[]) List<String> tiers,
  }) = _BuanLevel;

  factory BuanLevel.fromJson(Map<String, dynamic> json) => _$BuanLevelFromJson(json);
}

/// `GET /buan/streak` — günlük seri ve bu haftanın 7 günü.
@freezed
abstract class BuanStreak with _$BuanStreak {
  const factory BuanStreak({
    required int days,

    /// "10. günde +500 bonus" — panelden.
    int? bonusDay,
    int? bonusAmount,
    @Default(<BuanStreakDay>[]) List<BuanStreakDay> week,
  }) = _BuanStreak;

  factory BuanStreak.fromJson(Map<String, dynamic> json) => _$BuanStreakFromJson(json);
}

@freezed
abstract class BuanStreakDay with _$BuanStreakDay {
  const factory BuanStreakDay({required DateTime date, @Default(false) bool done, @Default(false) bool today}) = _BuanStreakDay;

  factory BuanStreakDay.fromJson(Map<String, dynamic> json) => _$BuanStreakDayFromJson(json);
}

/// Bursa Hesabı cüzdanının okunma durumu (canlı `cuzdan`): okundu, kapalı ("yakında"), hesap bağlı değil, şu an alınamadı.
enum BuanWalletState { open, closed, notLinked, unavailable }

/// BU'AN özeti (canlı `GET buan/ozetim`, mock `GET /buan/summary`): bakiye kutusunun tek kaynağı. Büyük sayı
/// [spendable] (Bursa Hesabı'nda harcanabilir; cüzdan okunamazsa null, yerine [wallet] notu), altında döküm.
@freezed
abstract class BuanSummary with _$BuanSummary {
  const BuanSummary._();

  const factory BuanSummary({
    /// Hediye için harcanabilir (bakiye − rezerve); cüzdan okunamazsa null.
    int? spendable,

    /// Açık hediye taleplerine ayrılmış puan; cüzdan okunamazsa null.
    int? reserved,

    /// Bu sitede kazanılıp hesaba yazılan (görev + bonus + program; `puanlarim.kazanilanToplam` ile aynı).
    @Default(0) int totalEarned,

    /// Hediyeye harcanan (iadeler düşülmüş); cüzdan okunamazsa null.
    int? spent,

    /// Onay ya da hesaba yazılma bekleyen puan (görev + bonus).
    @Default(0) int pendingApproval,
    @JsonKey(unknownEnumValue: BuanWalletState.unavailable) @Default(BuanWalletState.open) BuanWalletState wallet,
  }) = _BuanSummary;

  factory BuanSummary.fromJson(Map<String, dynamic> json) => _$BuanSummaryFromJson(json);

  /// Büyük sayının yerine geçecek not: cüzdan okunamadı ya da sayı yok.
  bool get hasSpendable => wallet == BuanWalletState.open && spendable != null;
}

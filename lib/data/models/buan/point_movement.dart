import 'package:freezed_annotation/freezed_annotation.dart';

part 'point_movement.freezed.dart';
part 'point_movement.g.dart';

/// Bursa Hesabı puan hareketinin türü (canlı `tip`): kazanım, hediye harcaması, iade, süre dolumu; geri kalanlar
/// (`Manuel`, `HesapKapanisi`, `HesapBirlestirme`, bilinmeyen) [other]. Puan kampanyası iptalinin geri alması
/// (`Ters` + kaynak `kampanya_iptal`) iade değil, [campaignReverted] (ortak karar 0058).
enum PointMovementType { earn, spend, refund, expiry, campaignReverted, other }

/// Bursa Hesabı puanının (BU'AN bakiyesi) tek hareketi; bütün kaynaklar (yalnız bu uygulama değil). [amount] işaretli.
@freezed
abstract class PointMovement with _$PointMovement {
  const factory PointMovement({
    required String id,
    @JsonKey(unknownEnumValue: PointMovementType.other) @Default(PointMovementType.other) PointMovementType type,
    required int amount,

    /// Kazanımın başlığı ya da hediye adı; yoksa null (ekran türden başlık kurar).
    String? title,

    /// Puan kampanyasından (kaynak `kampanya` / `kampanya_iptal`): başlıksız satır "Puan kampanyası" yazar.
    @Default(false) bool campaign,

    /// Çocuğun cüzdanında velinin hediye harcaması ya da iadesi (`ebeveynKullandi`): satırda "Velin kullandı".
    @Default(false) bool parentUsed,
    required DateTime at,
  }) = _PointMovement;

  factory PointMovement.fromJson(Map<String, dynamic> json) => _$PointMovementFromJson(json);
}

/// `GET puan-hareketlerim` sayfası, yeniden eskiye.
@freezed
abstract class PointMovementPage with _$PointMovementPage {
  const factory PointMovementPage({
    @Default(<PointMovement>[]) List<PointMovement> items,

    /// Sonraki sayfa; son sayfada null.
    int? nextPage,
  }) = _PointMovementPage;

  factory PointMovementPage.fromJson(Map<String, dynamic> json) => _$PointMovementPageFromJson(json);
}

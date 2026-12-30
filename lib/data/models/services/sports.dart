import 'package:freezed_annotation/freezed_annotation.dart';

import 'facility.dart';
import 'registration_status.dart';

part 'sports.freezed.dart';
part 'sports.g.dart';

/// Döneme bağlı olmayan spor okulu programlarının seçicideki satırı: sunucuda dönem değil, kimliği uygulamada sabit.
/// Adı boştur, çeviriden yazılır.
const noTermId = '*donemsiz';

/// Dönem. [label] kısa ad ("5. Dönem"); [group] üst dönem ("2026-2027 Kış Spor Okulları"), seçicide başlık olur.
@freezed
abstract class SportTerm with _$SportTerm {
  const factory SportTerm({
    required String id,
    required String label,
    @Default('') String group,
    DateTime? start,
    DateTime? end,
  }) = _SportTerm;

  factory SportTerm.fromJson(Map<String, dynamic> json) => _$SportTermFromJson(json);
}

@freezed
abstract class AgeGroup with _$AgeGroup {
  const factory AgeGroup({required String id, required String label}) = _AgeGroup;

  factory AgeGroup.fromJson(Map<String, dynamic> json) => _$AgeGroupFromJson(json);
}

/// Branşın belirli dönem + yaş grubundaki programı ([itemId]).
@freezed
abstract class BranchOffer with _$BranchOffer {
  const factory BranchOffer({
    required String termId,
    required String ageGroupId,
    required String itemId,
    @Default(0) int left,

    /// Seans seçilerek satılır: canlıda yalnız `kayitModeli: SEANS` (ör. kort kiralama); dönemlik programda (spor
    /// okulu) takvimde seans yoktur, grup başvuruda seçilir. Kart her iki durumda program sayfasını açar; seansla
    /// satılanda saat oradan Başvur'la seans ekranında seçilir.
    @Default(true) bool sessionSale,

    /// Branşta birden çok program varsa seçim listesinde: tesis, yaş aralığı, ders günleri (1 = Pazartesi) ve saat.
    @Default('') String facility,
    int? minAge,
    int? maxAge,
    @Default(<int>[]) List<int> days,
    @Default('') String start,
    @Default('') String end,
  }) = _BranchOffer;

  factory BranchOffer.fromJson(Map<String, dynamic> json) => _$BranchOfferFromJson(json);
}

@freezed
abstract class SportBranch with _$SportBranch {
  const factory SportBranch({
    required String id,
    required String name,
    @Default('ball') String icon,
    @Default(3) int tile,
    @Default(<BranchOffer>[]) List<BranchOffer> offers,
  }) = _SportBranch;

  factory SportBranch.fromJson(Map<String, dynamic> json) => _$SportBranchFromJson(json);
}

/// `GET /services/sports-branches` — dönemler, yaş grupları ve branşlar tek yanıtta.
@freezed
abstract class SportsCatalog with _$SportsCatalog {
  const factory SportsCatalog({
    @Default(<SportTerm>[]) List<SportTerm> terms,
    @Default(<AgeGroup>[]) List<AgeGroup> ageGroups,
    @Default(<SportBranch>[]) List<SportBranch> branches,
  }) = _SportsCatalog;

  factory SportsCatalog.fromJson(Map<String, dynamic> json) => _$SportsCatalogFromJson(json);
}

/// `GET /services/tennis-products` — özel ders, kortlar, kurs, akademi, pickleball, kort kirası. Canlıda `programlar`
/// (`sporDali=tenis`) satırı + tesisin ilçesi ve fotoğrafı (`tesisler`). Mock sözleşmesinde yalnız ad/alt satır var,
/// diğer alanlar boş kalır (sayfa onları çizmez).
@freezed
abstract class TennisProduct with _$TennisProduct {
  const TennisProduct._();

  const factory TennisProduct({
    required String id,
    required String itemId,
    required String name,
    @Default('') String subtitle,
    @Default(5) int tile,

    /// Boş → tüm yaş grupları.
    @Default(<String>[]) List<String> ageGroupIds,

    /// Kategori (canlı `kategoriAdi`: "Açık Kort", "Özel Ders").
    @Default('') String category,

    /// Tesis: kimlik, ad, ilçe ve kapak fotoğrafı (`tesisler` kapak, 800 boy); boşsa bilinmiyor.
    @Default('') String facilityId,
    @Default('') String facility,
    @Default('') String district,
    String? facilityImageUrl,

    /// Yaş sınırı; null → sınır yok.
    int? minAge,
    int? maxAge,

    /// Seans / ders günleri (1 = Pazartesi … 7 = Pazar), saat aralığı ("08:00"–"22:00") ve bir seansın süresi (dk).
    @Default(<int>[]) List<int> weekdays,
    @Default('') String start,
    @Default('') String end,
    int? slotMinutes,

    /// Programın ilk ve son günü (aynı günse tek gün yazılır).
    DateTime? firstDay,
    DateTime? lastDay,

    /// Ücret ve birimi (kort kiralama seans başına, kurs dönem başına); 0 → ücretsiz, null → bilinmiyor.
    num? price,
    @JsonKey(unknownEnumValue: PriceUnit.unknown) @Default(PriceUnit.unknown) PriceUnit priceUnit,

    /// Kayıt durumu (canlı `kayitDurumu` + `doluluk`); null → bilinmiyor.
    RegistrationStatus? registration,

    /// Kalan yer (seansla satılanda seans başına değil programın); null → bilinmiyor.
    int? remaining,

    /// Seans seçilerek satılır (canlı `kayitModeli: SEANS`, kort kiralama). Satır yine program sayfasını açar.
    @Default(false) bool sessionSale,
  }) = _TennisProduct;

  factory TennisProduct.fromJson(Map<String, dynamic> json) => _$TennisProductFromJson(json);

  /// Şu an başvurulabilir (kayıt açık, dolu değil).
  bool get open => registration?.canApply ?? false;
}

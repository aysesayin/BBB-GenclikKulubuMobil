import 'package:freezed_annotation/freezed_annotation.dart';

part 'program_conditions.freezed.dart';
part 'program_conditions.g.dart';

/// Şartın katılımcı için durumu (`SAGLANIYOR` / `EKSIK`); null = değerlendirilmedi.
enum ConditionStatus { met, missing }

/// Şartın istediği beyan. [code] yer tutmada `beyanlar` sözlüğüne `"true"` ile gider; [text] sunucunun Türkçe metni
/// (kayıtta saklanan metin). [customText]: metin panelde yazıldı, aynen gösterilir; değilse standart cümledir, bilinen
/// kodlar uygulama dilinde gösterilir.
@freezed
abstract class ConditionDeclaration with _$ConditionDeclaration {
  const factory ConditionDeclaration({required String code, @Default('') String text, @Default(false) bool customText}) =
      _ConditionDeclaration;

  factory ConditionDeclaration.fromJson(Map<String, dynamic> json) => _$ConditionDeclarationFromJson(json);
}

/// Katılım şartı maddesi (`SartMaddesiDto`). [type] sunucunun kriter tipi (`VELI_IZNI`, `REFAKATCI`, `YETERLILIK`…).
@freezed
abstract class ConditionItem with _$ConditionItem {
  const ConditionItem._();

  const factory ConditionItem({
    required String id,
    @Default('') String type,

    /// Sağlanmazsa başvuru alınmaz (uygulama `ENGELLE`); değilse bilgi/uyarı.
    @Default(false) bool required,
    @Default('') String title,

    /// Panelde yazılan açıklama ([note]).
    @Default('') String message,
    int? ageMin,
    int? ageMax,
    ConditionStatus? status,
    @Default(<ConditionDeclaration>[]) List<ConditionDeclaration> declarations,
    String? documentType,

    /// Beyan belgenin yerine geçer ("izin belgesi yükle ya da eşlik edeceğini beyan et"): kutulardan biri yeter.
    @Default(false) bool declarationReplacesDocument,

    /// `belge-yukle:{tür}` ya da `beyan:{kod}`.
    String? action,
  }) = _ConditionItem;

  factory ConditionItem.fromJson(Map<String, dynamic> json) => _$ConditionItemFromJson(json);

  /// Personel onaylı yeterlilik: beyanla karşılanmaz, eğitmen panelden verir.
  static const competenceType = 'YETERLILIK';

  /// Veli izni: izin beyanı (ya da belge) veya velinin eşlik beyanı ([escortCode]) yeter; eşlik yalnız çocuk adına
  /// başvuruda sayılır (sunucu `VeliIzniDegerlendirici`). "Veli izni ya da veli eşliği"nde iki kutu birbirinin yerine geçer.
  static const parentConsentType = 'VELI_IZNI';
  static const escortCode = 'REFAKATCI';

  /// Personele özel programın hedef kitlesi (ortak karar 0078): beyan ya da belgeyle giderilemez; `EKSIK` ise kişi
  /// kaydolamaz, kayıt düğmesi yerine açıklama gösterilir.
  static const audienceType = 'HEDEF_KITLE';

  /// Ön denetimde ve yer tutmada aynı engelin neden kodu.
  static const audienceReasonCode = 'uygunluk.hedef_kitle';

  bool get isCompetence => type == competenceType;

  /// Kutulardan biri yeter (belgeye denk beyan, veli izni); değilse hepsi işaretlenmeli.
  bool get anyDeclarationSuffices => declarationReplacesDocument || type == parentConsentType;

  /// Sunucu sağlandı dediyse ya da beyan kutuları işaretliyse: belgeye denk beyanda ve veli izninde biri, düz beyanda
  /// hepsi. [child]: başvuru çocuk adına mı (veli izninde eşlik beyanı yalnız o zaman sayılır).
  bool satisfied(Set<String> checked, {bool child = true}) {
    if (status == ConditionStatus.met) return true;
    if (declarations.isEmpty) return false;
    final parentConsent = type == parentConsentType;
    bool counts(ConditionDeclaration d) => checked.contains(d.code) && (child || !parentConsent || d.code != escortCode);
    return declarationReplacesDocument || parentConsent ? declarations.any(counts) : declarations.every(counts);
  }

  /// Başlığın altındaki açıklama; ekrandaki beyan kutusunun cümlesi zaten buysa ikinci kez yazılmaz. Sunucu sağlandı
  /// dediyse kutu çizilmez, açıklama kalır.
  String? get note {
    final text = message.trim();
    final repeated = status != ConditionStatus.met && declarations.any((d) => d.text.trim() == text);
    return text.isEmpty || repeated ? null : text;
  }

  /// Eksikse Belgelerim'de yüklenecek tür: eylemdeki, yoksa şartın belge türü.
  String? get uploadType => status == ConditionStatus.missing ? documentTypeOfAction(action) ?? documentType : null;
}

/// `belge-yukle:VELI_IZIN_BELGESI` → `VELI_IZIN_BELGESI`; başka eylemde null.
String? documentTypeOfAction(String? action) {
  const prefix = 'belge-yukle:';
  if (action == null || !action.startsWith(prefix) || action.length == prefix.length) return null;
  return action.substring(prefix.length);
}

/// `GET programlar/{id}/sartlar?cocukId=` (`KatilimSartlariDto`): katılımcıya uygulanan şartlar.
@freezed
abstract class ProgramConditions with _$ProgramConditions {
  const ProgramConditions._();

  const factory ProgramConditions({
    int? age,
    @Default(<ConditionItem>[]) List<ConditionItem> items,

    /// Katılımcının niteliği programın ücretsiz listesinde (`engelli`, `ogrenci:lise`…): ücret 0.
    String? feeExemption,

    /// Veli eşlikli yaş bandı: veli de kayıt olur ve kontenjandan düşer; ücreti (0 = ücretsiz). null = gerekmez.
    double? parentFee,
  }) = _ProgramConditions;

  factory ProgramConditions.fromJson(Map<String, dynamic> json) => _$ProgramConditionsFromJson(json);

  bool get parentRegistration => parentFee != null;

  /// Personele özel programda katılımcı hedef kitlede değil (`HEDEF_KITLE` maddesi `EKSIK`; site `personelDisiMi`).
  bool get outsideAudience =>
      items.any((i) => i.type == ConditionItem.audienceType && i.status == ConditionStatus.missing);

  /// Şartların tanıdığı beyan kodları; yer tutmaya yalnız bunlar gider.
  Set<String> get declarationCodes => {
    for (final i in items)
      for (final d in i.declarations) d.code,
  };
}

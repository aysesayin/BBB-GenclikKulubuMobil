import 'package:freezed_annotation/freezed_annotation.dart';

import 'registration_status.dart';

part 'facility.freezed.dart';
part 'facility.g.dart';

/// Yaş kuralları — değerler API'den gelir (panelden yönetilir).
/// [minAge]–[guardianUntil] veli refakatiyle, sonrası [permissionUntil]'e kadar veli izin belgesiyle.
@freezed
abstract class AgeRules with _$AgeRules {
  const factory AgeRules({
    @Default(6) int minAge,
    @Default(15) int guardianUntil,
    @Default(17) int permissionUntil,
  }) = _AgeRules;

  factory AgeRules.fromJson(Map<String, dynamic> json) => _$AgeRulesFromJson(json);
}

/// Tesise bağlı olmayan yüzme programlarının Havuzlar'daki kartı: sunucuda tesis değil, kimliği uygulamada sabit. Adı
/// boştur, kart başlığı çeviriden yazılır.
const offSitePoolId = '*tesissiz';

/// Havuz (tesis) kartı: Fethiye, Mihraplı, Gürsu, Kestel.
@freezed
abstract class Pool with _$Pool {
  const factory Pool({
    required String id,
    required String name,
    @Default('') String district,

    /// "Olimpik", "Yarı olimpik", "Kapalı" — API içeriği.
    @Default('') String typeLabel,

    /// Pastel karo indeksi (1–6).
    @Default(3) int tile,

    /// Kapak fotoğrafı (canlı `kapak.medyaId`); yoksa kartta dalga çizimi.
    String? imageUrl,

    /// Şu an kaydı açık, antrenörün seçmediği yüzme hizmeti sayısı; null → bilinmiyor (kartta satır yok).
    int? openCount,
  }) = _Pool;

  factory Pool.fromJson(Map<String, dynamic> json) => _$PoolFromJson(json);
}

/// `GET /services/pools` — havuzlar + ortak kurallar aynı yanıtta.
@freezed
abstract class PoolCatalog with _$PoolCatalog {
  const factory PoolCatalog({
    @Default(<Pool>[]) List<Pool> items,
    @Default(AgeRules()) AgeRules ageRules,
    @Default(true) bool dailySwimConfirmation,
  }) = _PoolCatalog;

  factory PoolCatalog.fromJson(Map<String, dynamic> json) => _$PoolCatalogFromJson(json);
}

enum PriceUnit { session, term, monthly, hourly, unknown }

/// Haftalık seans: gün (1 = Pazartesi … 7 = Pazar) ve başlangıç saati ("08:00").
@freezed
abstract class WeeklySlot with _$WeeklySlot {
  const factory WeeklySlot({required int day, @Default('') String start}) = _WeeklySlot;

  factory WeeklySlot.fromJson(Map<String, dynamic> json) => _$WeeklySlotFromJson(json);
}

/// Tesis hizmet kalemi: Günlük Giriş, Yetişkin Üye, Kurs, Alt Yapı, Teknik Kurs, Engelli Saati…
@freezed
abstract class ServiceItem with _$ServiceItem {
  const ServiceItem._();

  const factory ServiceItem({
    required String id,
    required String title,
    @Default('') String facilityId,
    @Default(<String>[]) List<String> tags,
    @Default(0) num price,
    @JsonKey(unknownEnumValue: PriceUnit.unknown) @Default(PriceUnit.session) PriceUnit priceUnit,
    @Default(3) int tile,

    /// İkon anahtarı: wave, users, cap, tennis …
    @Default('wave') String icon,

    /// Kayıt durumu (canlı `kayitDurumu` + `doluluk`); null → bilinmiyor.
    RegistrationStatus? registration,

    /// Kısa ad (canlı `kategoriAdi`: "Yüzme Bilen Üye"); boşsa [title] gösterilir.
    @Default('') String shortTitle,

    /// Dönem: kimlik, kısa ad ("5. Dönem"), üst dönem ("2026-2027 Yetişkin Kış Sezonu") ve ders tarihleri.
    @Default('') String termId,
    @Default('') String termLabel,
    @Default('') String termGroup,
    DateTime? termStart,
    DateTime? termEnd,

    /// Yaş sınırı; null → sınır yok.
    int? minAge,
    int? maxAge,

    /// Ders/seans günleri: 1 = Pazartesi … 7 = Pazar.
    @Default(<int>[]) List<int> weekdays,

    /// Bütün seanslar aynı saatte başlıyorsa "20:00"; değilse boş.
    @Default('') String startTime,

    /// Kalan yer; null → bilinmiyor.
    int? remaining,

    /// Kaydı antrenör yapar (canlı `kayitModeli` DAVETLI); uygulamadan kayıt alınmaz.
    @Default(false) bool invited,

    /// Seansla satılır (canlı `kayitModeli` SEANS) → seans ekranı; değilse program sayfası (gruplar + Başvur).
    /// Mock sözleşmesinde yok → seans ekranı.
    @Default(true) bool sessionSale,

    /// Yalnız tek cinsiyete açık: 'KADIN' | 'ERKEK'; boş → herkese.
    @Default('') String genderOnly,

    /// Seansların cinsiyet türleri (canlı `cinsiyetler`): 'ERKEK' | 'KADIN' | 'KARISIK'; boş → bilinmiyor.
    /// Kadınlara ve erkeklere ayrı seansı olan programda ikisi de vardır.
    @Default(<String>[]) List<String> genders,

    /// Haftalık seans saatleri (canlı `seansSaatleri`; yoksa ders günleri + başlangıç saati): gün/saat süzgeci.
    @Default(<WeeklySlot>[]) List<WeeklySlot> slots,

    /// Kalan yer yok (sitedeki `doluMu`): seansla satılmayan, kontenjanı olan programın kalanı 0.
    @Default(false) bool full,

    /// Branş anahtarı (canlı `sporDaliSlug`); boş → bilinmiyor.
    @Default('') String branch,

    /// Tesissiz programın yeri (canlı `yer`, düz metin); tesisli programda boş.
    @Default('') String place,
  }) = _ServiceItem;

  factory ServiceItem.fromJson(Map<String, dynamic> json) => _$ServiceItemFromJson(json);

  bool get isFree => price <= 0;

  /// Listede gösterilecek ad.
  String get displayTitle => shortTitle.isNotEmpty ? shortTitle : title;

  /// Şu an kayıt alınıyor (dolu ya da bekleme listesi olsa bile). Durum bilinmiyorsa (mock) açık sayılır.
  bool get registrationOpen => !invited && (registration == null || registration!.code == RegistrationCode.open);
}

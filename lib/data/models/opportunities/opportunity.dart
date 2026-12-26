import 'package:freezed_annotation/freezed_annotation.dart';

part 'opportunity.freezed.dart';
part 'opportunity.g.dart';

/// Kod teslim tipi (C3): indirim kodu · QR + 6 haneli yedek kod · PNR → QR.
enum ClaimType { code, qr, pnr }

/// Liste filtresi; [query] sunucuya giden `filter=` değeri.
enum OpportunityFilter {
  popular('popular'),
  nearby('nearby'),
  newest('new'),
  ending('ending'),
  favorites('favs');

  const OpportunityFilter(this.query);
  final String query;
}

/// `GET /opportunities` liste öğesi.
@freezed
abstract class Opportunity with _$Opportunity {
  const Opportunity._();

  const factory Opportunity({
    required String id,
    required String title,
    required String brand,

    /// Sitedeki adres `/firsatlar/{slug}` (canlı `slug`; paylaşım bağlantısı). Mock verisinde boş.
    @Default('') String slug,
    @Default('') String logoText,
    String? logoUrl,
    String? imageUrl,
    @Default('') String categoryId,
    @Default('') String discountLabel,
    @JsonKey(unknownEnumValue: ClaimType.code) @Default(ClaimType.code) ClaimType claimType,

    /// "2,4 km", "Tüm şehir", "Online" — sunucu metni.
    @Default('') String locationLabel,
    int? distanceMeters,

    /// Boş = süresiz (canlı `bitisAni` null).
    DateTime? endsAt,

    /// Kalan kod (canlı `kalanStok`): 0 = tükendi; null = stok sınırsız ya da panelde sayı gizli.
    int? stockRemaining,

    /// Toplam kod (canlı `stok`); sınırsızsa ya da sayı gizliyse null.
    int? stockTotal,
    @Default(false) bool isFavorite,
    @Default(false) bool isNew,

    /// Elle öne çıkarılan ya da son 30 günde en çok yakalanan (canlı `populerMi`); kartta "Popüler".
    @Default(false) bool isPopular,

    /// Yalnız kasada QR'lı fırsatta: kasada okutunca kazanılan BU'AN (0 = ödülsüz). Kartta "+N BU'AN".
    @Default(0) int buanReward,

    /// Görsel alanının pastel tonu: 1–6 → `palette.tile1..tile6`.
    @Default(1) int tone,
  }) = _Opportunity;

  factory Opportunity.fromJson(Map<String, dynamic> json) => _$OpportunityFromJson(json);

  /// Tükendi: yalnız kalan sayıdan anlaşılır; sayısı gizli fırsatta [stockTotal] boş gelir (sözleşme `mobil-firsat.md`).
  bool get soldOut => stockRemaining == 0;

  /// Çubuğun doluluğu; sayı yoksa (sınırsız ya da gizli) null, çubuk çizilmez.
  double? get stockRatio => switch ((stockRemaining, stockTotal)) {
    (final left?, final total?) when total > 0 => (left / total).clamp(0, 1).toDouble(),
    _ => null,
  };

  /// Stok %20'nin altında → sıcak pembe çubuk ve yazı.
  bool get isLowStock => switch (stockRatio) {
    final r? => r < .2,
    null => false,
  };

  /// Takvim günü farkı (bugün bitiyorsa 0); süresiz fırsatta null.
  int? daysLeft(DateTime now) {
    final e = endsAt?.toLocal();
    if (e == null) return null;
    final d = DateTime(e.year, e.month, e.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    return d < 0 ? 0 : d;
  }

  // TODO(varsayım): "Bitmek üzere" = son 5 gün (tasarımdaki örneklerde 3 ve 5 gün kalanlar işaretli).
  bool isEndingSoon(DateTime now) => switch (daysLeft(now)) {
    final d? => d <= 5,
    null => false,
  };

  /// Bitiş anı geçti mi (süresiz fırsat geçmez).
  bool isExpired(DateTime now) => endsAt?.isBefore(now) ?? false;
}

/// Kategori karosu (`GET /opportunities/categories`). [icon] → `OppIcons.byKey`.
/// [usageRank] küçükten büyüğe sıralanır (en çok kullanılan önce).
@freezed
abstract class OpportunityCategory with _$OpportunityCategory {
  const factory OpportunityCategory({
    required String id,
    required String label,
    @Default('grid') String icon,
    @Default(6) int tone,
    @Default(0) int usageRank,
  }) = _OpportunityCategory;

  factory OpportunityCategory.fromJson(Map<String, dynamic> json) => _$OpportunityCategoryFromJson(json);
}

/// Fırsat şubesi (mini harita + yol tarifi).
@freezed
abstract class OpportunityBranch with _$OpportunityBranch {
  const factory OpportunityBranch({
    required String name,
    @Default('') String distanceLabel,
    @Default('') String hours,
    String? address,
    double? lat,
    double? lng,
  }) = _OpportunityBranch;

  factory OpportunityBranch.fromJson(Map<String, dynamic> json) => _$OpportunityBranchFromJson(json);
}

/// Detay uç noktası liste alanlarını da düz biçimde içerir → [summary].
Object? _self(Map<dynamic, dynamic> json, String _) => json;

/// `GET /opportunities/{id}`.
@Freezed(toJson: false)
abstract class OpportunityDetail with _$OpportunityDetail {
  const OpportunityDetail._();

  const factory OpportunityDetail({
    @JsonKey(readValue: _self) required Opportunity summary,
    @Default('') String categoryName,
    String? bannerUrl,

    /// İş ortağının tam ticari ünvanı (panelde "Ticari ünvan"); kartta yalnız kısa marka adı görünür.
    String? partnerTitle,

    /// İş ortağının web adresi (`https://`).
    String? website,

    /// Fırsatın uzun açıklaması ("Fırsat hakkında").
    String? description,

    /// İş ortağının tanıtım metni ("Fırsatı sunan" bölümünde).
    String? partnerDescription,

    /// Kod alındıktan sonra kaç saat geçerli; boş = fırsat bitene dek.
    int? codeValidityHours,

    /// Kişi başı talep sınırı (0 = belirtilmemiş).
    @Default(0) int perPersonLimit,

    /// Oturum açmış kullanıcının kalan talep hakkı (canlı `kalanHak`); oturumsuz istekte boş.
    int? remainingClaims,
    int? minAge,
    int? maxAge,

    /// Kasada okutunca kazanılacak BU'AN (0 = ödül yok; canlı `buanKazanim`, yalnız `KASADA_QR`).
    @Default(0) int buanReward,
    @Default(<String>[]) List<String> steps,
    @Default(<String>[]) List<String> conditions,
    @Default(<String>[]) List<String> validity,
    OpportunityBranch? branch,

    /// Yaş sınırı vb. kurallar sunucuda değerlendirilir (panelden yönetilir).
    @Default(true) bool eligible,
    String? ineligibleReason,

    /// Kullanıcı bu fırsatı zaten yakaladıysa (aktif kod var).
    @Default(false) bool isClaimed,

    /// Aynı iş ortağının diğer görünür fırsatları (canlı `isOrtagininDigerleri`, en çok 4; liste kartı alanları).
    @Default(<Opportunity>[]) List<Opportunity> partnerOthers,

    /// Aynı kategoriden başka iş ortaklarının fırsatları (canlı `benzerler`, en çok 4).
    @Default(<Opportunity>[]) List<Opportunity> similar,
  }) = _OpportunityDetail;

  factory OpportunityDetail.fromJson(Map<String, dynamic> json) => _$OpportunityDetailFromJson(json);

  bool get soldOut => summary.soldOut;
}

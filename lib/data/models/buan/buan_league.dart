import 'package:freezed_annotation/freezed_annotation.dart';

part 'buan_league.freezed.dart';
part 'buan_league.g.dart';

enum BuanLeagueScope { global, district }

/// Kişinin lige katılımı (canlı `katilim`). Mock'ta hep [joined].
enum BuanLeagueJoin {
  joined,

  /// Katılmıyor: açık rıza ve ilçeyle katılabilir (`POST buan/lig/katilim`).
  notJoined,

  /// 18 yaş altı: katılımı veli açar.
  parentRequired,

  /// 18 yaş altı ve veliye bağlı değil.
  ineligible,
}

/// Satırın kademe hareketi bölgesi (canlıda sunucu hesaplar, yalnız Genel'de).
enum BuanLeagueZone { promotion, relegation }

@freezed
abstract class BuanLeagueEntry with _$BuanLeagueEntry {
  const factory BuanLeagueEntry({
    required int rank,
    required String userId,

    /// Sunucu "Ad S." biçiminde gönderir; istemci yine de kısaltır (KVKK).
    required String name,
    @Default('') String initials,

    /// Profil görseli (canlıda `gorselAdresi`, HTTPS); null → baş harfler. 18 yaş altında sunucu yalnız hazır avatar döner.
    String? avatarUrl,
    required int points,
    @Default(false) bool isMe,
    String? districtId,

    /// Sunucunun verdiği bölge ([BuanLeague.serverZones]); null → güvenli bölge.
    BuanLeagueZone? zone,
  }) = _BuanLeagueEntry;

  factory BuanLeagueEntry.fromJson(Map<String, dynamic> json) => _$BuanLeagueEntryFromJson(json);
}

@freezed
abstract class BuanDistrict with _$BuanDistrict {
  const factory BuanDistrict({required String id, required String name}) = _BuanDistrict;

  factory BuanDistrict.fromJson(Map<String, dynamic> json) => _$BuanDistrictFromJson(json);
}

/// Lig merdivenindeki kademe ([BuanLeague.tiers], alttan üste).
@freezed
abstract class BuanLeagueTier with _$BuanLeagueTier {
  const factory BuanLeagueTier({
    /// Kademenin kimliği; adla değil bununla eşleştirilir (ad panelden değişebilir).
    required int order,
    required String name,
    @Default(0) int promoteCount,
    @Default(0) int relegateCount,

    /// Kişi lige katılıyor ve bu kademede.
    @Default(false) bool mine,
  }) = _BuanLeagueTier;

  factory BuanLeagueTier.fromJson(Map<String, dynamic> json) => _$BuanLeagueTierFromJson(json);
}

/// Velinin çocuğu ve lig durumu (canlı `buan/lig/cocuklar`). 18 yaş altı çocuk lige yalnız velinin onayıyla katılır;
/// çocuğun Bursa Hesabı ile en az bir kez girmiş olması gerekir ([hasAccount]).
@freezed
abstract class BuanChildLeague with _$BuanChildLeague {
  const factory BuanChildLeague({
    required String childId,
    required String name,
    @Default(false) bool hasAccount,

    /// 18 yaşında ya da büyük: lige kendisi katılır.
    @Default(false) bool adult,
    @Default(false) bool joined,
    String? districtId,
  }) = _BuanChildLeague;

  factory BuanChildLeague.fromJson(Map<String, dynamic> json) => _$BuanChildLeagueFromJson(json);
}

/// `GET /buan/leaderboard?scope=&district=` — haftalık lig.
@freezed
abstract class BuanLeague with _$BuanLeague {
  const factory BuanLeague({
    /// Yanıtın gerçekten ait olduğu kapsam (mock tüm kapsamlar için aynı veriyi döner).
    @JsonKey(unknownEnumValue: BuanLeagueScope.global) @Default(BuanLeagueScope.global) BuanLeagueScope scope,
    required String tierName,
    String? promoteTo,
    String? relegateTo,
    @Default(0) int promoteCount,
    @Default(0) int relegateCount,
    required DateTime seasonEndsAt,
    @Default(<BuanLeagueEntry>[]) List<BuanLeagueEntry> entries,
    BuanLeagueEntry? me,
    int? pointsToPromotion,
    String? districtId,
    @Default(<BuanDistrict>[]) List<BuanDistrict> districts,

    /// Lig panelden açık mı (canlı `etkin`); kapalıysa sıralama boş.
    @Default(true) bool enabled,
    @Default(BuanLeagueJoin.joined) BuanLeagueJoin join,

    /// İlçe bu andan sonra değiştirilebilir; null → şimdi değiştirilebilir.
    DateTime? districtChangeAt,

    /// İlçe sıralaması başka ilçeye bakılarak gezilebilir mi (mock). Canlıda İlçe kişinin kendi ilçesidir.
    @Default(true) bool districtBrowsable,

    /// Bölgeler satırlarda ([BuanLeagueEntry.zone]) sunucudan gelir (canlı; sıralama ilk 50 satırdır, düşme bölgesi
    /// listenin sonundan hesaplanamaz).
    @Default(false) bool serverZones,

    /// Bütün kademeler, alttan üste (canlı `kademeler`); boşsa lig seçici yok.
    @Default(<BuanLeagueTier>[]) List<BuanLeagueTier> tiers,

    /// Kişinin kademesi (katılmıyorsa başlangıç) ve sıralaması gösterilen kademe ([BuanLeagueTier.order]).
    int? ownTier,
    int? shownTier,
  }) = _BuanLeague;

  const BuanLeague._();

  factory BuanLeague.fromJson(Map<String, dynamic> json) => _$BuanLeagueFromJson(json);

  /// Başka bir kademenin sıralaması gösteriliyor: salt okunur, kişinin sırası ve yükselmeye kalan yok.
  bool get watching => ownTier != null && shownTier != null && ownTier != shownTier;
}

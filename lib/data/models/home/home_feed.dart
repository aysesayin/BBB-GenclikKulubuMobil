import 'package:freezed_annotation/freezed_annotation.dart';

import '../projects/project.dart';
import 'home_items.dart';

part 'home_feed.freezed.dart';
part 'home_feed.g.dart';

/// `GET /home` — Keşfet ekranının tüm blokları tek çağrıda.
/// [blocks] panelin belirlediği sırayı verir (bilinmeyen anahtarlar yok sayılır).
@freezed
abstract class HomeFeed with _$HomeFeed {
  const factory HomeFeed({
    /// Misafirde null.
    HomeUser? user,

    /// Misafirde null.
    HomeWallet? wallet,

    /// Giriş serisi (gün), cüzdandan bağımsız: canlıda `buan/seri`'den dolar (cüzdan yokken de çip çizilir). null →
    /// okunamadı ya da misafir; mock akışında seri [wallet]'tadır.
    int? streak,
    @Default(0) int unreadCount,
    @Default(<String>[]) List<String> blocks,
    @Default(<HomeStory>[]) List<HomeStory> stories,
    @Default(<HomeTask>[]) List<HomeTask> tasks,
    @Default(<HomeBanner>[]) List<HomeBanner> banners,
    @Default(<HomeShortcut>[]) List<HomeShortcut> shortcuts,

    /// Projeler bölümü (canlı `projeler`, panelde "menüde göster" açık olanlar); boş → bölüm çizilmez.
    @Default(<ProjectSummary>[]) List<ProjectSummary> projects,
    @Default(<HomeDeal>[]) List<HomeDeal> deals,
    @Default(<HomeEvent>[]) List<HomeEvent> events,
    HomeNearby? nearby,
    HomeLeague? league,
  }) = _HomeFeed;

  factory HomeFeed.fromJson(Map<String, dynamic> json) => _$HomeFeedFromJson(json);
}

@freezed
abstract class HomeUser with _$HomeUser {
  const factory HomeUser({required String firstName, @Default('') String lastName}) = _HomeUser;

  factory HomeUser.fromJson(Map<String, dynamic> json) => _$HomeUserFromJson(json);
}

@freezed
abstract class HomeWallet with _$HomeWallet {
  const factory HomeWallet({@Default(0) int balance, @Default(0) int streak}) = _HomeWallet;

  factory HomeWallet.fromJson(Map<String, dynamic> json) => _$HomeWalletFromJson(json);
}

/// "Yakınındaki Yerler" mini haritası: haritada gösterilen yerler ve kalanların sayısı.
@freezed
abstract class HomeNearby with _$HomeNearby {
  const HomeNearby._();

  const factory HomeNearby({
    /// Haritadaki yerler (en çok 3). Konum biliniyorsa en yakın önce ve mesafeli; bilinmiyorsa liste sırasıyla,
    /// mesafesiz.
    @Default(<HomeNearbyPlace>[]) List<HomeNearbyPlace> places,

    /// Haritada gösterilmeyen yerlerin sayısı ("+21 yer").
    @Default(0) int moreCount,
  }) = _HomeNearby;

  factory HomeNearby.fromJson(Map<String, dynamic> json) => _$HomeNearbyFromJson(json);

  /// Kişinin konumu biliniyor: ilk yer en yakını, mesafesi var.
  bool get located => places.firstOrNull?.distanceMeters != null;

  /// Toplam yer sayısı (konum yokken "24 yer").
  int get total => places.length + moreCount;
}

/// Mini haritadaki bir yer.
@freezed
abstract class HomeNearbyPlace with _$HomeNearbyPlace {
  const factory HomeNearbyPlace({
    required String id,
    required String name,

    /// Çizim ve etiket anahtarı: building (gençlik merkezi) · target (okçuluk) · pool · tennis · ball (diğer spor).
    @Default('ball') String kind,

    /// Konum ya da tesis koordinatı bilinmiyorsa null.
    int? distanceMeters,

    /// Yol tarifi için; koordinatsız tesiste null.
    double? lat,
    double? lng,
  }) = _HomeNearbyPlace;

  factory HomeNearbyPlace.fromJson(Map<String, dynamic> json) => _$HomeNearbyPlaceFromJson(json);
}

/// Haftalık lig kartı.
@freezed
abstract class HomeLeague with _$HomeLeague {
  const factory HomeLeague({
    required String tier,
    required int rank,

    /// Sezon bitimine kalan saniye (sunucu saatine göre).
    @Default(0) int secondsLeft,

    /// Yükselme bölgesine ilerleme 0–1.
    @Default(0) double progress,
    @Default(0) int pointsToPromotion,

    /// Yükselmeye yakın (sunucu hesaplar; ör. kalan ≤ 1000) → kart "Bugünün Görevleri"nin hemen altına taşınır.
    // TODO(varsayım): Eşik (1000 BUAN) sunucuda; istemci yalnız bayrağı okur.
    @Default(false) bool nearPromotion,

    /// Yükselme yok (en üst kademe) → kart kalan puan yerine yalnız kademeyi yazar.
    @Default(false) bool topTier,
  }) = _HomeLeague;

  factory HomeLeague.fromJson(Map<String, dynamic> json) => _$HomeLeagueFromJson(json);
}

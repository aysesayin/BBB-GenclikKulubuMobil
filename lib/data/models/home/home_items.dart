import 'package:freezed_annotation/freezed_annotation.dart';

import '../content/page_slider.dart';
import 'app_link.dart';

part 'home_items.freezed.dart';
part 'home_items.g.dart';

/// Hikâye halkası (Keşfet üst şeridi).
///
/// Canlıda halkalar kaynağa göre gruplanır (15 Ara 2026, tasarım A): [kind] `opportunity` · `event` · `news` ·
/// `announcement`. Halka, kaynaktaki hikâye sayısı kadar dilime bölünür. [slidesSeen] dilimlerin görülme durumunu
/// sırayla taşır. [kind] boşsa eski tek hikâye halkasıdır: [icon] ve [tone] ile çizilir, tek dilimi [seen].
@freezed
abstract class HomeStory with _$HomeStory {
  const HomeStory._();

  const factory HomeStory({
    required String id,
    required String label,

    /// İkon anahtarı (bkz. `HomeIcons.of`).
    @Default('megaphone') String icon,

    /// Pastel karo tonu 1–6 (`palette.tile1..6`).
    @Default(1) int tone,

    /// Tüm dilimler görüldü mü?
    @Default(false) bool seen,

    /// Kaynak türü (boş: tek hikâye).
    @Default('') String kind,

    /// Dilimlerin görülme durumu, hikâyedeki sırayla. Boşsa tek dilim ([seen]).
    @Default(<bool>[]) List<bool> slidesSeen,

    /// Çizimdeki kısa yazı: etkinlik halkasında en yakın etkinliğin ayın günü ("18").
    @Default('') String badge,
  }) = _HomeStory;

  factory HomeStory.fromJson(Map<String, dynamic> json) => _$HomeStoryFromJson(json);

  /// Dilim sayısı (en az 1).
  int get segments => slidesSeen.isEmpty ? 1 : slidesSeen.length;

  /// [i]. dilim görüldü mü?
  bool segmentSeen(int i) => slidesSeen.isEmpty ? seen : slidesSeen[i];

  /// Görülmemiş dilim sayısı.
  int get unseen => slidesSeen.isEmpty ? (seen ? 0 : 1) : slidesSeen.where((s) => !s).length;

  /// Görüntüleyicide ekrana gelen segmentler ([viewed], hikâyedeki sırayla) görülmüş sayılır; akış yenilenmeden
  /// dönüşte halka doğru dilimleri gri çizer.
  HomeStory withViewed(Set<int> viewed) {
    if (viewed.isEmpty) return this;
    if (slidesSeen.isEmpty) return copyWith(seen: true);
    final flags = [for (final (i, s) in slidesSeen.indexed) s || viewed.contains(i)];
    return copyWith(slidesSeen: flags, seen: !flags.contains(false));
  }
}

/// "Bugünün Görevleri" kartı.
@freezed
abstract class HomeTask with _$HomeTask {
  const factory HomeTask({
    required String id,
    required String title,
    @Default('') String subtitle,
    @Default(0) int points,

    /// 0–1 arası ilerleme (halka).
    @Default(0) double progress,
    @Default('sparkle') String icon,

    /// Halka/ikon vurgu rengi: green · teal · pink · purple · yellow.
    @Default('teal') String accent,
    required AppLink link,
  }) = _HomeTask;

  factory HomeTask.fromJson(Map<String, dynamic> json) => _$HomeTaskFromJson(json);
}

/// Banner karuseli öğesi (1400×800 görsel oranı 1.75).
@freezed
abstract class HomeBanner with _$HomeBanner {
  const factory HomeBanner({
    required String id,
    @Default('') String kicker,
    required String title,
    String? ctaLabel,

    /// Zemin tonu, sitedeki hero geçişleri: opportunity (kulüp turkuaz-yeşil) · event (havuz mavi) · spin (spor
    /// yeşil) · buan (mor).
    @Default('buan') String tone,
    required AppLink link,

    /// Sitedeki slayt sahnesi (`sahne`: kulup · havuz · spor · buan): kartın sağındaki çizim. Yoksa (duyuru, kurs)
    /// genel sahne çizilir.
    String? scene,

    /// Fotoğraf adresi (öne çıkan tesis). Varsa kart, sahne yerine çerçeveli fotoğraf gösterir.
    String? image,

    /// Başlığın altındaki konum satırı (tesisin ilçesi); yoksa çizilmez.
    String? place,

    /// Fotoğrafın köşesindeki çıkartmanın anahtarı (`HomeFacilitySticker`: building · pool · tennis · target · ball).
    String? icon,

    /// Başlıksız slayt: dolu ise kart sayfa üstü slider'ın çizimiyle gösterilir, yukarıdaki alanlar kullanılmaz.
    @JsonKey(includeFromJson: false, includeToJson: false) PageSlide? slide,

    /// [slide] kampanya görünümünde (`gorunum: B`): yalnız ilk butonu çizilir.
    @JsonKey(includeFromJson: false, includeToJson: false) @Default(false) bool campaign,
  }) = _HomeBanner;

  factory HomeBanner.fromJson(Map<String, dynamic> json) => _$HomeBannerFromJson(json);
}

/// Kısayol ızgarası öğesi.
@freezed
abstract class HomeShortcut with _$HomeShortcut {
  const factory HomeShortcut({
    required String id,
    required String label,
    required String icon,
    @Default(1) int tone,
    required AppLink link,
  }) = _HomeShortcut;

  factory HomeShortcut.fromJson(Map<String, dynamic> json) => _$HomeShortcutFromJson(json);
}

/// "Sana Özel Fırsatlar" kartı.
@freezed
abstract class HomeDeal with _$HomeDeal {
  const factory HomeDeal({
    required String id,
    required String brand,
    @Default('') String logo,

    /// Kartın sol üstündeki rozet: "%25", "1+1".
    @Default('') String badge,
    required String title,

    /// Bitişi olmayan fırsatta null ("Süresiz").
    int? daysLeft,
    @Default(3) int tone,

    /// Fırsat kategorisi (`ULASIM` …): kart görselindeki canlı sahneyi seçer.
    @Default('') String categoryId,
  }) = _HomeDeal;

  factory HomeDeal.fromJson(Map<String, dynamic> json) => _$HomeDealFromJson(json);
}

/// "Bu Hafta Etkinlikler" satırı.
@freezed
abstract class HomeEvent with _$HomeEvent {
  const factory HomeEvent({
    required String id,
    required String title,
    required DateTime startsAt,
    @Default('') String place,
    @Default(0) int capacity,
    @Default(0) int filled,
    @Default(2) int tone,
  }) = _HomeEvent;

  factory HomeEvent.fromJson(Map<String, dynamic> json) => _$HomeEventFromJson(json);
}

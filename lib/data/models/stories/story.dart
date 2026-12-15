import 'package:freezed_annotation/freezed_annotation.dart';

import '../home/app_link.dart';

part 'story.freezed.dart';
part 'story.g.dart';

/// `GET /stories/{id}` — bir hikâye ve segmentleri (her segment 6 sn).
@freezed
abstract class Story with _$Story {
  const factory Story({
    required String id,
    @Default('') String author,
    @Default('') String authorInitials,
    required DateTime publishedAt,
    @Default(<StorySlide>[]) List<StorySlide> slides,
  }) = _Story;

  factory Story.fromJson(Map<String, dynamic> json) => _$StoryFromJson(json);
}

@freezed
abstract class StorySlide with _$StorySlide {
  const factory StorySlide({
    required String id,
    @Default('') String tag,
    required String title,
    @Default('') String body,
    String? ctaLabel,
    AppLink? link,

    /// Zemin teması: teal · buan · fresh.
    @Default('teal') String theme,

    /// Canlıda yüklenmiş görsel (tesis kapağı; fırsat, program, haber görseli). Yoksa ya da açılmazsa [art] sahnesi.
    String? imageUrl,

    /// Varsayılan sahne: deal · event · registration · place · news · announcement. Boş → [theme] zemini (eski hikâye).
    @Default('') String art,

    /// Sahnenin alt türü: fırsat kategorisi (`YEMEK`), spor dalı (`yuzme`), tesis çizimi (`pool`), etkinlik kategorisi.
    @Default('') String motif,

    /// Sahneye basılan kısa yazı: indirim ("%20"), etkinlik günü ("19"), ders saati ("08:00–10:00"), ilçe.
    @Default('') String stamp,

    /// Fırsat kuponunun tonu (1–6); 0 → 3.
    @Default(0) int tone,

    /// Kartın başlığı: etkinlik kategorisi ("Doğa Yürüyüşü"), kurs adı ("Cimnastik Spor Okulu"), fırsatın iş ortağı
    /// ("FURPA").
    @Default('') String label,

    /// Fırsat: iş ortağının logo kısaltması ("FRP") ve varsa logo görseli.
    @Default('') String logo,
    String? logoUrl,

    /// Fırsat kategorisinin ikon anahtarı (`bag`, `book` …; `OppIcons.byKey`).
    @Default('') String icon,

    /// Fırsatın kullanımı: `qr` kasada okutulur, `code` indirim kodu.
    @Default('') String usage,

    /// Fırsatın son günü.
    DateTime? endsAt,

    /// Etkinliğin başlangıcı (biletteki gün, ay, saat).
    DateTime? startsAt,

    /// Kursun ders günleri: 1 Pazartesi … 7 Pazar.
    @Default(<int>[]) List<int> weekdays,

    /// Kursun farklı saatlerde birden çok grubu var: [stamp] en erken başlangıç–en geç bitiş ("… arası").
    @Default(false) bool manySlots,

    /// Kursun yaş aralığı.
    int? minAge,
    int? maxAge,

    /// Kartta büyük yazılan sayı: BU'AN ödülü, anketin soru sayısı, kalan gün …
    @Default(0) int count,

    /// Ücretsiz kurs: ders kartında "Ücretsiz" rozeti.
    @Default(false) bool free,

    /// Yer: tesis ya da şube adı.
    @Default('') String place,

    /// Segmentin kendi yayın anı (canlıda haber / duyuru). Yoksa başlıkta hikâyenin [Story.publishedAt] kullanılır.
    DateTime? publishedAt,

    /// Bu cihazda daha önce görüldü mü? Görüntüleyici ilk görülmemiş segmentten başlar.
    @Default(false) bool seen,
  }) = _StorySlide;

  factory StorySlide.fromJson(Map<String, dynamic> json) => _$StorySlideFromJson(json);
}

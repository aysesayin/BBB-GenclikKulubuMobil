import '../home/app_link.dart';

/// Sayfanın üstündeki slider (`GET icerik/slider?yol=&platform=MOBIL`; sözleşme `docs/entegrasyon/mobil-slider.md`).
/// Bütünüyle panelden gelir; hazır ya da örnek slayt yoktur (ortak karar 0048).
class PageSlider {
  const PageSlider({required this.slides, this.interval = defaultInterval, this.campaign = false});

  final List<PageSlide> slides;

  /// Slaytın ekranda kalma süresi (`otomatikGecisSn`, 3–30 sn).
  final Duration interval;

  /// `gorunum: B` (kampanya afişi): kendiliğinden ilerlemez, slaytın yalnız ilk butonu çizilir (sitedeki gibi).
  final bool campaign;

  /// Sitedeki varsayılan (`otomatikGecisSn` yoksa ya da aralık dışındaysa).
  static const defaultInterval = Duration(seconds: 7);
}

class PageSlide {
  const PageSlide({
    required this.title,
    this.kicker,
    this.body = const [],
    this.tone = 1,
    this.imageUrl,
    this.imageAlt,
    this.actions = const [],
  });

  final String title;
  final String? kicker, imageUrl, imageAlt;

  /// Metin parçaları; `**vurgu**` arasındakiler kalın.
  final List<({String text, bool strong})> body;

  /// Zemin tonu 1–4 (kulüp · havuz · spor · BU'AN).
  final int tone;

  /// En çok iki buton. Üyelik butonu ("Hemen Üye Ol") `register` hedeflidir; girişli kişide çizilmez.
  final List<({String label, AppLink link})> actions;
}

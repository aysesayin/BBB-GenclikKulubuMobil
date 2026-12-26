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

/// Görselin bağlantısı. [address] site yolu ya da `https://` adresi: alt metin yoksa ekran okuyucudaki ad bundan kurulur.
typedef SlideTarget = ({String address, AppLink link});

class PageSlide {
  const PageSlide({
    this.title = '',
    this.tab = '',
    this.kicker,
    this.body = const [],
    this.tone = 1,
    this.imageUrl,
    this.imageAlt,
    this.ownMobileImage = false,
    this.imageTarget,
    this.actions = const [],
  });

  /// Boş olabilir; o zaman [imageUrl] doludur.
  final String title;

  /// Göstergedeki ad (`sekme`).
  final String tab;
  final String? kicker, imageUrl, imageAlt;

  /// Metin parçaları; `**vurgu**` arasındakiler kalın.
  final List<({String text, bool strong})> body;

  /// Zemin tonu 1–4 (kulüp · havuz · spor · BU'AN).
  final int tone;

  /// Telefona ayrı görsel girilmiş (çerçeve 800×500 oranında; yoksa 1400×560).
  final bool ownMobileImage;

  /// Görselin tamamının bağlantısı (`gorselHedef`); yalnız yazısız slaytta dolu.
  final SlideTarget? imageTarget;

  /// Yazısız slayt: görsel karartılmadan, kırpılmadan çizilir, metin alanı yoktur (sözleşme `mobil-slider.md`).
  bool get imageOnly => imageUrl != null && title.isEmpty && kicker == null && body.isEmpty;

  /// Göstergede ve ekran okuyucuda; boşsa çizen "Slayt 2" yazar.
  String get name => tab.isEmpty ? title : tab;

  /// En çok iki buton. Üyelik butonu ("Hemen Üye Ol") `register` hedeflidir; girişli kişide çizilmez.
  final List<({String label, AppLink link})> actions;
}

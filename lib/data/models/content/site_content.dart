import '../home/app_link.dart';

/// Ekranın konusuna bağlı sabit SSS kodları (backend `docs/entegrasyon/mobil-sss.md` §2): havuz, tenis gibi bölümler
/// kendi kodunu ister. Kategoriler artık panelden yönetilir; adı ve sırası [FaqCategoryInfo] ile `icerik/sss/kategoriler`
/// ucundan gelir. Kodu panelde olmayan bölüm boş/hatalı yanıtta hiç çizilmez.
enum FaqCategory {
  general('GENEL'),
  pool('HAVUZ'),
  sportsSchool('SPOR_OKULU'),
  tennis('TENIS'),
  event('ETKINLIK'),
  facility('TESIS'),
  membership('UYELIK'),
  payment('ODEME');

  const FaqCategory(this.code);
  final String code;
}

/// `GET icerik/sss/kategoriler` öğesi `{kod, ad, sira}`: görünür ve yayında sorusu olan kategori. [code] serbest metindir
/// (bilinen sabitlerle sınırlı değil); [name] panelde girilen ad, [order] paneldeki sıra.
class FaqCategoryInfo {
  const FaqCategoryInfo({required this.code, required this.name, this.order = 0});

  /// Mock zarfı (`content.faq.categories.json`): `{code, name, order}`.
  factory FaqCategoryInfo.fromJson(Map<String, dynamic> j) => FaqCategoryInfo(
    code: '${j['code'] ?? ''}'.trim(),
    name: '${j['name'] ?? ''}'.trim(),
    order: (j['order'] as num?)?.toInt() ?? 0,
  );

  final String code, name;
  final int order;

  /// Çizilecek liste: kodu ya da adı boş olan ve tekrar eden kod düşer; [order]'a göre sıralanır (eşitlikte gelen sıra).
  static List<FaqCategoryInfo> normalize(Iterable<FaqCategoryInfo> raw) {
    final seen = <String>{};
    final kept = [for (final c in raw) if (c.code.isNotEmpty && c.name.isNotEmpty && seen.add(c.code)) c];
    final indexed = [for (var i = 0; i < kept.length; i++) (i, kept[i])]
      ..sort((a, b) => a.$2.order != b.$2.order ? a.$2.order.compareTo(b.$2.order) : a.$1.compareTo(b.$1));
    return [for (final (_, c) in indexed) c];
  }

  @override
  bool operator ==(Object other) => other is FaqCategoryInfo && other.code == code && other.name == name && other.order == order;

  @override
  int get hashCode => Object.hash(code, name, order);

  @override
  String toString() => 'FaqCategoryInfo($code, $name, $order)';
}

/// Popup biçimi, kitlesi, tetikleyicisi ve sıklığı (`PopupGorunumu`). Kitle ve sıklık uygulamada uygulanır.
enum PopupFormat { modal, bottomCard, image }

enum PopupAudience { everyone, guest, member }

enum PopupTrigger { immediate, delay, scroll }

enum PopupFrequency { everyVisit, oncePerDay, once, hideDaysAfterClose }

/// `GET icerik/popuplar` öğesi. [html] temizlenmiş HTML; görsel tam adres (mobil boy tercih edilir).
class SitePopup {
  const SitePopup({
    required this.id,
    this.title,
    this.html,
    this.imageUrl,
    this.imageAlt,
    this.primaryLabel,
    this.primaryLink,
    this.primaryAddress,
    this.secondaryLabel,
    this.secondaryLink,
    this.format = PopupFormat.modal,
    this.audience = PopupAudience.everyone,
    this.trigger = PopupTrigger.immediate,
    this.triggerValue = 0,
    this.frequency = PopupFrequency.everyVisit,
    this.frequencyDays = 0,
  });

  final String id;
  final String? title, html, imageUrl, imageAlt, primaryLabel, secondaryLabel;
  final AppLink? primaryLink, secondaryLink;

  /// [primaryLink]'in paneldeki adresi: adsız afişte ekran okuyucuya bağlantının gittiği yer söylenir.
  final String? primaryAddress;
  final PopupFormat format;
  final PopupAudience audience;
  final PopupTrigger trigger;

  /// GECIKME: saniye (1–120), KAYDIRMA: yüzde (10–90).
  final int triggerValue;
  final PopupFrequency frequency;

  /// KAPATINCA_N_GUN: gün (1–365).
  final int frequencyDays;
}

/// Banner türü (`BannerTuru`): üstte ince duyuru şeridi ya da sayfa içinde görsel banner.
enum SiteBannerKind { strip, image }

/// Üst şeridin görünümü (`gorunum`; sözleşme `mobil-banner.md` §2.1, site `bannerGorunumu.ts`): renk + simge + ekran
/// okuyucu etiketi. Bilinmeyen ya da boş değer [info] sayılır; görsel bannerda hep [info].
enum SiteBannerLook {
  info('BILGI'),
  warning('UYARI'),
  test('TEST');

  const SiteBannerLook(this.code);
  final String code;

  static SiteBannerLook of(Object? v) => values.firstWhere((l) => l.code == v, orElse: () => info);
}

/// Üst şeridin sayfa kaydırılınca davranışı (`kaydirma`; sözleşme `mobil-banner.md` §2.5, site `bannerKaydirma.ts`):
/// [scrolls] içerikle kayar, [fixed] ekranın üstünde sabit kalır, [hides] aşağı kaydırınca gizlenir, yukarı kaydırınca
/// döner. Bilinmeyen ya da boş değer [scrolls] sayılır; görsel bannerda hep [scrolls].
enum SiteBannerScroll {
  scrolls('KAYAR'),
  fixed('SABIT'),
  hides('GIZLENIR');

  const SiteBannerScroll(this.code);
  final String code;

  static SiteBannerScroll of(Object? v) => values.firstWhere((s) => s.code == v, orElse: () => scrolls);
}

/// `GET icerik/bannerlar` öğesi.
class SiteBanner {
  const SiteBanner({
    required this.id,
    required this.kind,
    this.look = SiteBannerLook.info,
    this.text,
    this.linkLabel,
    this.link,
    this.linkAddress,
    this.imageUrl,
    this.imageAlt,
    this.dismissible = false,
    this.scroll = SiteBannerScroll.scrolls,
    this.marquee = false,
  });

  final String id;
  final SiteBannerKind kind;
  final SiteBannerLook look;
  final String? text, linkLabel, imageUrl, imageAlt;
  final AppLink? link;

  /// [link]'in paneldeki adresi: adsız görselde ekran okuyucuya bağlantının gittiği yer söylenir.
  final String? linkAddress;
  final bool dismissible;
  final SiteBannerScroll scroll;

  /// `kayanYazi`: şerit metni yatay akar (hareketi azalt açıksa akmaz, tam görünür).
  final bool marquee;
}

/// Haber / duyuru listesi öğesi (`IcerikOzeti`).
class NewsItem {
  const NewsItem({required this.id, required this.title, required this.slug, this.summary, this.imageUrl, this.publishedAt, this.featured = false});

  final String id, title, slug;
  final String? summary, imageUrl;
  final DateTime? publishedAt;
  final bool featured;
}

/// İçerik kategorisi (`IcerikKategoriGorunumu`): haber süzgeci.
class ContentCategory {
  const ContentCategory({required this.name, required this.slug});

  final String name, slug;
}

/// Haber/duyuru türü: liste ucu (`icerik/haberler` · `icerik/duyurular`) ve kategori tipi.
enum NewsKind {
  news('HABER'),
  announcement('DUYURU');

  const NewsKind(this.code);
  final String code;
}

/// `GET icerik/sayfa/{slug}` (haber, duyuru ya da kurumsal sayfa). [html] sunucuda temizlenmiş gövde.
class ContentPage {
  const ContentPage({required this.title, this.sitePath, this.summary, this.html = '', this.coverUrl, this.coverAlt, this.gallery = const []});

  final String title;

  /// Sitedeki adres (`siteYolu`: `/haberler/…`, `/duyurular/…`, `/sayfa/…`); üstteki slider bununla sorulur.
  final String? sitePath;
  final String? summary, coverUrl, coverAlt;
  final String html;
  final List<String> gallery;
}

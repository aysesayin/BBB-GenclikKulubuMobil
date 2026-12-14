import '../home/app_link.dart';

/// SSS kategorileri (`SssKategorisi`): ekran başına bir kategori (backend `docs/entegrasyon/mobil-sss.md` §2).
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

/// `GET icerik/bannerlar` öğesi.
class SiteBanner {
  const SiteBanner({
    required this.id,
    required this.kind,
    this.text,
    this.linkLabel,
    this.link,
    this.imageUrl,
    this.imageAlt,
    this.dismissible = false,
  });

  final String id;
  final SiteBannerKind kind;
  final String? text, linkLabel, imageUrl, imageAlt;
  final AppLink? link;
  final bool dismissible;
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
  const ContentCategory({required this.id, required this.name, required this.slug});

  final String id, name, slug;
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
  const ContentPage({required this.title, this.summary, this.html = '', this.coverUrl, this.coverAlt, this.gallery = const []});

  final String title;
  final String? summary, coverUrl, coverAlt;
  final String html;
  final List<String> gallery;
}

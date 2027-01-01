import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/html_text.dart';
import '../../../../core/utils/server_time.dart';
import '../../../models/content/page_slider.dart';
import '../../../models/content/site_content.dart';
import '../../../models/home/app_link.dart';
import '../../../models/profile/support.dart';
import '../../../models/search/search_response.dart';
import '../../../models/search/search_result.dart';
import 'content_mappers.dart';
import 'place_mappers.dart';

/// Site içeriği uçları (`arama`, `icerik/sss|popuplar|bannerlar|haberler|kategoriler|sayfa`, `diller`) → modeller.
abstract final class SiteContentMappers {
  static String _s(Object? v) => ContentMappers.str(v).trim();

  static String? _n(Object? v) {
    final s = _s(v);
    return s.isEmpty ? null : s;
  }

  static String? _image(Object? v) => _n(v) == null ? null : PlaceMappers.imageUrl(_s(v));

  /// Göreli site yolu (`/…`) ya da `https://` adresi → uygulama hedefi; başka şema düşer.
  static AppLink? link(Object? v) {
    final raw = _s(v);
    final safe = (raw.startsWith('/') && !raw.startsWith('//')) || raw.toLowerCase().startsWith('https://');
    if (!safe) return null;
    final link = HomeContentMappers.linkFor(raw);
    // Sitenin kökü (`/`): `linkFor` karşılık vermez, dokununca ana ekran açılır.
    return link.type == 'announcement' ? const AppLink(type: 'home') : link;
  }

  /// [link] açılabiliyorsa adresi.
  static String? _address(Object? v) => link(v) == null ? null : _s(v);

  // ---- Arama

  /// `AramaYaniti {sorgu, toplam, gruplar[{kategori, toplam, sonuclar[{baslik, ozet, yol, gorsel, tarih}]}]}`.
  /// Bilinmeyen kategori ve güvensiz yollu öğe düşer.
  static SearchResponse searchResponse(Map<String, dynamic> j) => SearchResponse(
    groups: [
      for (final g in (j['gruplar'] as List?) ?? const [])
        if (g is Map && SearchCategories.isKnown(_s(g['kategori'])))
          _group(g.cast<String, dynamic>()),
    ],
  );

  static SearchGroupData _group(Map<String, dynamic> g) {
    final category = _s(g['kategori']);
    final items = [
      for (final o in (g['sonuclar'] as List?) ?? const [])
        if (o is Map) ?searchItem(o.cast<String, dynamic>(), category),
    ];
    return SearchGroupData(category: category, total: ContentMappers.int_(g['toplam'], items.length), items: items);
  }

  static SearchResult? searchItem(Map<String, dynamic> o, String category) {
    final path = _s(o['yol']);
    final link = path.startsWith('/') && !path.startsWith('//') ? HomeContentMappers.linkFor(path) : null;
    if (link == null) return null;
    final date = parseAn(o['tarih']);
    final summary = _n(o['ozet']);
    return SearchResult(
      id: link.id ?? path,
      type: typeOf(category),
      title: _s(o['baslik']),
      subtitle: summary ?? (date == null ? '' : _date(date)),
      category: category,
      link: link,
      imageUrl: _image(o['gorsel']),
    );
  }

  static SearchResultType typeOf(String category) => switch (category) {
    SearchCategories.facility => SearchResultType.place,
    SearchCategories.pool || SearchCategories.sportsSchool || SearchCategories.tennis => SearchResultType.program,
    SearchCategories.event => SearchResultType.event,
    SearchCategories.news => SearchResultType.news,
    SearchCategories.announcement => SearchResultType.announcement,
    SearchCategories.faq => SearchResultType.faq,
    SearchCategories.opportunity => SearchResultType.opportunity,
    _ => SearchResultType.page,
  };

  static String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  // ---- SSS

  /// `SssGorunumu {id, soru, cevap (temizlenmiş HTML), kategori}`.
  static FaqItem? faq(Map<String, dynamic> j) {
    final q = _s(j['soru']), a = _s(j['cevap']);
    if (q.isEmpty || a.isEmpty) return null;
    return FaqItem(id: _s(j['id']), question: q, answer: a, category: _n(j['kategori']));
  }

  /// `icerik/sss/kategoriler` → `[{kod, ad, sira}]`. Kod serbest metindir (bilinmeyen kod da listelenir); adı boş olan
  /// düşer (ad uydurulmaz, ortak karar 0048); `sira`ya göre sıralanır.
  static List<FaqCategoryInfo> faqCategories(Object? d) => FaqCategoryInfo.normalize([
    for (final j in Json.list(d, (j) => j))
      FaqCategoryInfo(code: _s(j['kod']), name: _s(j['ad']), order: ContentMappers.int_(j['sira'])),
  ]);

  // ---- Popup

  static SitePopup popup(Map<String, dynamic> j) => SitePopup(
    id: _s(j['id']),
    title: _n(j['baslik']),
    // Görünür metni olmayan gövde (`<p></p>`) boş alan açmasın.
    html: HtmlText.orNull(j['metin']),
    imageUrl: _image(j['gorselMobil']) ?? _image(j['gorsel']),
    imageAlt: _n(j['alt']),
    primaryLabel: _n(j['dugmeMetni']),
    primaryLink: link(j['baglanti']),
    primaryAddress: _address(j['baglanti']),
    secondaryLabel: _n(j['ikinciDugmeMetni']),
    secondaryLink: link(j['ikinciBaglanti']),
    format: switch (_s(j['bicim'])) {
      'ALT_KART' => PopupFormat.bottomCard,
      'GORSEL' => PopupFormat.image,
      _ => PopupFormat.modal,
    },
    audience: switch (_s(j['kitle'])) {
      'MISAFIR' => PopupAudience.guest,
      'UYE' => PopupAudience.member,
      _ => PopupAudience.everyone,
    },
    trigger: switch (_s(j['tetikleyici'])) {
      'GECIKME' => PopupTrigger.delay,
      'KAYDIRMA' => PopupTrigger.scroll,
      _ => PopupTrigger.immediate,
    },
    triggerValue: ContentMappers.int_(j['tetikDegeri']),
    frequency: switch (_s(j['siklik'])) {
      'GUNDE_BIR' => PopupFrequency.oncePerDay,
      'BIR_KEZ' => PopupFrequency.once,
      'KAPATINCA_N_GUN' => PopupFrequency.hideDaysAfterClose,
      _ => PopupFrequency.everyVisit,
    },
    frequencyDays: ContentMappers.int_(j['siklikGun']),
  );

  // ---- Banner

  /// `BannerGorunumu {bannerId, tur, gorunum, metin, baglantiMetni, baglanti, gorsel, gorselMobil, alt, kapatilabilirMi,
  /// siraNo, kaydirma, kayanYazi}`. `gorunum`, `kaydirma` ve `kayanYazi` yalnız şeritte anlamlı; bilinmeyen görünüm
  /// BILGI, bilinmeyen kaydırma KAYAR (sözleşme `mobil-banner.md` §1, §2.5).
  static SiteBanner? banner(Map<String, dynamic> j) {
    final kind = _s(j['tur']) == 'UST_SERIT' ? SiteBannerKind.strip : SiteBannerKind.image;
    final image = _image(j['gorselMobil']) ?? _image(j['gorsel']);
    final text = _n(j['metin']);
    // Şerit metinsiz, görsel banner görselsiz çizilemez (stok görsel yok, ortak karar 0048).
    if (kind == SiteBannerKind.strip ? text == null : image == null) return null;
    return SiteBanner(
      id: _s(j['bannerId']),
      kind: kind,
      look: kind == SiteBannerKind.strip ? SiteBannerLook.of(_s(j['gorunum']).trim().toUpperCase()) : SiteBannerLook.info,
      text: text,
      linkLabel: _n(j['baglantiMetni']),
      link: link(j['baglanti']),
      linkAddress: _address(j['baglanti']),
      imageUrl: image,
      imageAlt: _n(j['alt']),
      dismissible: j['kapatilabilirMi'] == true,
      scroll: kind == SiteBannerKind.strip ? SiteBannerScroll.of(_s(j['kaydirma']).trim().toUpperCase()) : SiteBannerScroll.scrolls,
      marquee: kind == SiteBannerKind.strip && j['kayanYazi'] == true,
    );
  }

  // ---- Sayfa üstü slider

  /// `SliderGorunumu {slaytlar[], otomatikGecisSn, gorunum}`; boş yanıt (204) ya da çizilecek slayt yoksa null.
  static PageSlider? pageSlider(Object? d) {
    if (d is! Map) return null;
    final slides = [
      for (final s in (d['slaytlar'] as List?) ?? const [])
        if (s is Map) ?slide(s.cast<String, dynamic>()),
    ];
    if (slides.isEmpty) return null;
    final seconds = ContentMappers.int_(d['otomatikGecisSn']);
    return PageSlider(
      slides: slides,
      interval: seconds >= 3 && seconds <= 30 ? Duration(seconds: seconds) : PageSlider.defaultInterval,
      campaign: _s(d['gorunum']) == 'B',
    );
  }

  /// Slayt `{sekme, ustBaslik, baslik, metin, gorsel, gorselMobil, alt, gorselHedef, ton, butonlar[]}`; ana sayfa
  /// `SLIDER` bloğunda da aynı biçim. Başlık ya da görsel yeter; ikisi de yoksa slayt düşer.
  static PageSlide? slide(Map<String, dynamic> j) {
    final title = _n(j['baslik']);
    final ownMobile = _media(j['gorselMobil']);
    final image = ownMobile ?? _media(j['gorsel']);
    if ((title == null && image == null) || j['aktif'] == false) return null;
    final tone = ContentMappers.int_(j['ton'], 1);
    // Yazılı slaytta görsel bağlantısı kullanılmaz.
    final imageOnly = title == null && _n(j['ustBaslik']) == null && _n(j['metin']) == null;
    return PageSlide(
      title: title ?? '',
      tab: _s(j['sekme']),
      kicker: _n(j['ustBaslik']),
      body: [
        for (final (i, part) in _s(j['metin']).split('**').indexed)
          if (part.isNotEmpty) (text: part, strong: i.isOdd),
      ],
      tone: tone >= 1 && tone <= 4 ? tone : 1,
      imageUrl: image,
      imageAlt: _n(j['alt']),
      ownMobileImage: ownMobile != null,
      imageTarget: imageOnly ? HomeContentMappers.slideTarget(j['gorselHedef']) : null,
      actions: [
        for (final b in ((j['butonlar'] as List?) ?? const []).take(2))
          if (b is Map)
            if (HomeContentMappers.slideButton(b.cast<String, dynamic>()) case (final label, final link)) (label: label, link: link),
      ],
    );
  }

  /// Slayt görseli medya kimliğidir; adres gelirse olduğu gibi okunur. 800 px telefon genişliğine yeter.
  static String? _media(Object? v) {
    final raw = _n(v);
    if (raw == null) return null;
    return raw.contains('/') ? _image(raw) : '${LiveEndpoints.mediaUrl(raw)}?boy=800';
  }

  // ---- Haber / duyuru

  /// `IcerikOzeti {id, baslik, slug, ozet, kapakGorsel, yayinTarihi, oneCikan}`.
  static NewsItem? news(Map<String, dynamic> j) {
    final slug = _s(j['slug']);
    if (slug.isEmpty) return null;
    return NewsItem(
      id: _s(j['id']),
      title: _s(j['baslik']),
      slug: slug,
      summary: _n(j['ozet']),
      imageUrl: _image(j['kapakGorsel']),
      publishedAt: parseAn(j['yayinTarihi']),
      featured: j['oneCikan'] == true,
    );
  }

  /// `IcerikKategoriGorunumu {kategoriId, ad, slug, tip}`: yalnız [kind] tipinin ve genel (`tip: null`) kategoriler.
  static ContentCategory? category(Map<String, dynamic> j, NewsKind kind) {
    final tip = _n(j['tip']);
    if (tip != null && tip != kind.code) return null;
    final slug = _s(j['slug']);
    return slug.isEmpty ? null : ContentCategory(name: _s(j['ad']), slug: slug);
  }

  /// `SayfaGorunumu {siteYolu, baslik, ozet, icerik, kapakGorsel, kapakAlt, gorseller[{medyaId, alt}]}`.
  static ContentPage page(Map<String, dynamic> j, {required String Function(String id) mediaUrl}) => ContentPage(
    sitePath: _n(j['siteYolu']),
    title: _s(j['baslik']),
    summary: _n(j['ozet']),
    html: _s(j['icerik']),
    coverUrl: _image(j['kapakGorsel']),
    coverAlt: _n(j['kapakAlt']),
    gallery: [
      for (final g in (j['gorseller'] as List?) ?? const [])
        if (g is Map && _n(g['medyaId']) != null) mediaUrl(_s(g['medyaId'])),
    ],
  );

  /// `DilDto[]` → küçük harf dil kodları.
  static Set<String> languageCodes(Object? d) => {
    for (final j in (d as List?) ?? const [])
      if (j is Map && _n(j['kod']) != null) _s(j['kod']).toLowerCase(),
  };
}

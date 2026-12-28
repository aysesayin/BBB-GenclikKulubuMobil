// Yazısız slayt, popup ve banner (sözleşmeler 2026-12-26): görsel karartılmadan ve kırpılmadan, boş alan bırakmadan
// çizilir; adsız görselin ekran okuyucudaki adı bağlantının gittiği yerdir.
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/page_slider.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/content/image_link_name.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/home_site_banners.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/page_slide_card.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/page_top_slider.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/popup_host.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/popup_views.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/safe_html_text.dart';
import 'package:bbb_genclik_kulubu_app/features/home/hero_tones.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_banner_carousel.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements ContentRepository {}

const _url = 'https://genclik.bursa.bel.tr/api/v1/medya/m1/icerik?boy=800';
const _pools = (address: '/havuzlar', link: AppLink(type: 'pools'));
const _button = (label: 'Havuzları gör', link: AppLink(type: 'pools'));
const _second = (label: 'Bütün etkinliklere göz at', link: AppLink(type: 'events'));
const _titled = PageSlide(title: 'Havuzlarda kayıtlar açık', kicker: 'Yaz dönemi', imageUrl: _url, actions: [_button]);

/// Gerçek yazı tipi: test yazı tipi çok daha geniş, taşma ölçümü yanıltırdı.
Future<void> loadNunito() async {
  final loader = FontLoader('Nunito');
  for (final w in [600, 700, 800, 900]) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
  }
  await loader.load();
}

/// Ekranı kurar; açılan rota [opened]'e yazılır.
Future<List<String>> _pump(WidgetTester tester, Widget child, {double width = 360, double scale = 1}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: ListView(children: [child]))),
    ],
    errorBuilder: (_, state) {
      opened.add(state.uri.path);
      return const SizedBox();
    },
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      routerConfig: router,
    ),
  );
  await tester.pump();
  await tester.pump();
  return opened;
}

void _register({PageSlider? slider, List<SiteBanner> banners = const []}) {
  final repo = _Repo();
  when(() => repo.pageSlider(any())).thenAnswer((_) async => Success(slider));
  when(repo.banners).thenAnswer((_) async => Success(banners));
  sl
    ..allowReassignment = true
    ..registerSingleton<ContentRepository>(repo);
  addTearDown(sl.reset);
}

/// Aynı slaytlar iki yerde: sayfa üstü slider ve ana sayfa karuseli.
Widget _host(String where, List<PageSlide> slides, {bool campaign = false}) {
  if (where == 'sayfa üstü') {
    _register(slider: PageSlider(slides: slides, campaign: campaign));
    return const PageTopSlider('/havuzlar');
  }
  return HomeBannerCarousel(
    banners: [
      for (final (i, s) in slides.indexed)
        HomeBanner(id: '$i', title: s.name, link: const AppLink(type: 'announcement'), slide: s, campaign: campaign),
    ],
  );
}

Finder get _scrim => find.byWidgetPredicate((w) => w is ColoredBox && (w.color == heroScrim || w.color == const Color(0x99000000)));
/// Butonun zeminli kutusu.
Finder _actionBox(String label) => find.ancestor(of: find.text(label), matching: find.byType(Pressable)).first;
Finder get _image => find.byType(CachedNetworkImage);

void main() {
  setUpAll(loadNunito);

  for (final where in ['sayfa üstü', 'karusel']) {
    group('yazısız slayt ($where)', () {
      testWidgets('karartma ve metin yok, görsel kırpılmaz; adı "Slayt N"', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _host(where, const [PageSlide(imageUrl: _url), PageSlide(imageUrl: _url)]));
        expect(_scrim, findsNothing);
        expect(find.descendant(of: find.byType(PageSlideCard), matching: find.byType(Text)), findsNothing);
        expect(tester.widget<CachedNetworkImage>(_image).fit, BoxFit.contain);
        // Çerçeve sitedeki 1400×560 oranında; görsel onu doldurur.
        final card = tester.getSize(find.byType(PageSlideCard));
        expect(card.width / card.height, closeTo(2.5, .05));
        expect(tester.getSize(_image), card);
        // İlk slaytın görseli ve göstergesi aynı adı taşır; ikinci yalnız göstergede.
        expect(find.bySemanticsLabel('Slayt 1'), findsNWidgets(2));
        expect(find.bySemanticsLabel('Slayt 2'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Slayt 2'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Slayt 2'), findsNWidgets(2));
        handle.dispose();
      });

      testWidgets('görselin tamamı bağlantı; ad alt metin, yoksa gidilen yer', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _host(where, const [PageSlide(imageUrl: _url, imageAlt: 'Yaz afişi', imageTarget: _pools)]));
        expect(find.bySemanticsLabel('Yaz afişi'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        final opened = await _pump(tester, _host(where, const [PageSlide(imageUrl: _url, imageTarget: _pools)]));
        expect(
          tester.getSemantics(find.bySemanticsLabel('Bağlantı: Havuzlar')),
          containsSemantics(isButton: true, hasTapAction: true),
        );
        await tester.tapAt(tester.getTopLeft(find.byType(PageSlideCard)) + const Offset(30, 30));
        await tester.pumpAndSettle();
        expect(opened, isNotEmpty);
        handle.dispose();
      });

      testWidgets('standart: butonlar kendi zeminiyle görselin altında', (tester) async {
        await _pump(tester, _host(where, const [PageSlide(imageUrl: _url, actions: [_button, _second])]));
        expect(_scrim, findsNothing);
        for (final label in ['Havuzları gör', 'Bütün etkinliklere göz at']) {
          expect(tester.getTopLeft(find.text(label)).dy, greaterThan(tester.getBottomLeft(_image).dy));
        }
      });

      testWidgets('kampanya: yalnız ilk buton, görselin üstünde sitedeki yerinde', (tester) async {
        await _pump(tester, _host(where, const [PageSlide(imageUrl: _url, actions: [_button, _second])], campaign: true));
        expect(_scrim, findsNothing);
        expect(find.text('Bütün etkinliklere göz at'), findsNothing);
        final card = tester.getRect(find.byType(PageSlideCard)), button = tester.getRect(_actionBox('Havuzları gör'));
        expect(tester.getRect(_image), card, reason: 'görsel kartın tamamında');
        expect(button.left - card.left, closeTo(64, .5));
        expect(card.bottom - button.bottom, closeTo(where == 'karusel' ? 40 : 56, .5));
        expect(button.height, greaterThanOrEqualTo(44));
      });

      testWidgets('kampanya: buton kendi yerine, görselin geri kalanı görselin bağlantısına gider', (tester) async {
        const slide = PageSlide(imageUrl: _url, imageTarget: _pools, actions: [_second]);
        Future<String> openedAt(Offset Function(Rect card, Rect button) at) async {
          final opened = await _pump(tester, _host(where, const [slide], campaign: true));
          final button = tester.getRect(_actionBox('Bütün etkinliklere göz at'));
          await tester.tapAt(at(tester.getRect(find.byType(PageSlideCard)), button));
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
          return opened.last;
        }

        final viaButton = await openedAt((_, b) => b.center);
        final viaImage = await openedAt((c, _) => c.topLeft + const Offset(30, 30));
        expect(viaButton, routeForLink(_second.link));
        expect(viaImage, routeForLink(_pools.link));
        expect(viaImage, isNot(viaButton));
        // Butonun hizasındaki boş alan ve hemen altı da görselindir.
        expect(await openedAt((_, b) => b.bottomCenter + const Offset(0, 8)), viaImage);
        expect(await openedAt((c, b) => Offset(c.right - 20, b.center.dy)), viaImage);
      });

      testWidgets('320 px ve büyük yazıda taşmaz; görsel görünür kalır', (tester) async {
        for (final (scale, campaign) in [(1.0, false), (1.0, true), (2.0, false), (2.0, true)]) {
          for (final slides in const [
            [PageSlide(imageUrl: _url, actions: [_button, _second])],
            [PageSlide(imageUrl: _url, actions: [_second])],
            [PageSlide(imageUrl: _url), _titled],
            // Başlıksız ama metinli slayt yazısız değildir.
            [PageSlide(imageUrl: _url, kicker: 'Yaz dönemi', body: [(text: 'Seansını seç, yerini ayırt', strong: false)], actions: [_button, _second])],
          ]) {
            await _pump(tester, _host(where, slides, campaign: campaign), width: 320, scale: scale);
            expect(tester.takeException(), isNull, reason: '$scale $campaign');
            if (campaign && slides.first.imageOnly && slides.first.actions.isNotEmpty) {
              final card = tester.getRect(find.byType(PageSlideCard)), button = tester.getRect(_actionBox(slides.first.actions.first.label));
              expect(card.expandToInclude(button), card, reason: '$scale');
            }
            if (slides.first.imageOnly) expect(tester.getSize(_image).height, greaterThan(60), reason: '$scale');
            await tester.pumpWidget(const SizedBox());
          }
        }
      });
    });
  }

  testWidgets('yazılı ve yazısız karışık: kart boyu değişmez, yazısızda karartma kalkar, metin gizlenir', (tester) async {
    await _pump(tester, _host('sayfa üstü', const [_titled, PageSlide(imageUrl: _url)]));
    expect(_scrim, findsWidgets);
    final size = tester.getSize(find.byType(PageSlideCard));
    await tester.tap(find.bySemanticsLabel('Slayt 2'));
    await tester.pumpAndSettle();
    expect(_scrim, findsNothing);
    expect(tester.getSize(find.byType(PageSlideCard)), size);
    expect(tester.getSize(_image), size);
    expect(find.text('Havuzları gör').hitTestable(), findsNothing);
  });

  testWidgets('telefona ayrı görsel: çerçeve 800×500; geniş ekranda en çok 320 px', (tester) async {
    const slides = [PageSlide(imageUrl: _url, ownMobileImage: true)];
    await _pump(tester, _host('sayfa üstü', slides));
    expect(tester.getSize(find.byType(PageSlideCard)), const Size(320, 200));
    await _pump(tester, _host('sayfa üstü', slides), width: 1000);
    expect(tester.getSize(find.byType(PageSlideCard)).height, 320);
  });

  testWidgets('gösterge: adlı slayt "2. slayt: Havuzlar"', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _host('sayfa üstü', const [PageSlide(imageUrl: _url), PageSlide(imageUrl: _url, tab: 'Havuzlar')]));
    expect(find.bySemanticsLabel('2. slayt: Havuzlar'), findsOneWidget);
    handle.dispose();
  });

  test('üyeliğe giden görsel: misafirde kayıt, girişli kişide sitedeki gibi Hesabım', () {
    const slide = PageSlide(imageUrl: _url, imageTarget: (address: '/kayit', link: AppLink(type: 'register')));
    SlideTarget? target({required bool member}) => slideItemFor(slide, member: member, access: ChildAccess.adult).target;
    expect(target(member: false)?.link.type, 'register');
    expect(target(member: true), (address: '/hesabim', link: const AppLink(type: 'profile')));
  });

  test('bağlantının gittiği yer sitedeki adla söylenir', () {
    final l = lookupAppLocalizations(const Locale('tr'));
    for (final (address, name) in [
      ('/', 'Ana sayfa'),
      ('/kayit', 'Hemen Üye Ol'),
      ('/hesabim', 'Hesabım'),
      ('/firsatlar?kategori=YEMEK', 'Fırsatlar'),
      ('/kurumsal', 'Hakkımızda'),
      ('/sayfa/yaz-kayitlari', 'yaz kayitlari'),
      ('https://www.bursa.bel.tr/haber/1', 'bursa.bel.tr'),
    ]) {
      expect(imageLinkName(l, address), 'Bağlantı: $name');
    }
    expect(imageLinkName(l, '/havuzlar', alt: ' Afiş '), 'Afiş');
    expect(imageLinkName(lookupAppLocalizations(const Locale('en')), '/havuzlar'), 'Link: Pools');
  });

  group('popup', () {
    Widget card(SitePopup p, {bool compact = false}) => Center(child: SitePopupCard(popup: p, compact: compact, onLink: (_) {}, onClose: () {}));

    testWidgets('yalnız görsel: başlık ve metin için yer ayrılmaz, görsel kırpılmaz; alt kartta da görünür', (tester) async {
      for (final compact in [false, true]) {
        await _pump(tester, card(const SitePopup(id: 'p', imageUrl: _url), compact: compact));
        expect(tester.takeException(), isNull);
        expect(tester.widget<CachedNetworkImage>(_image).fit, BoxFit.fitWidth);
        final column = find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Column)).first;
        expect(tester.getSize(column).height, tester.getSize(_image).height, reason: 'görselin dışında boşluk yok');
        expect(find.byType(AppButton), findsNothing);
        expect(find.byType(IconButton).hitTestable(), findsOneWidget, reason: 'görsel yüklenmese de kapanır');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('görsel ve düğme: yalnız düğme alanı; başlıksız metin çizilir', (tester) async {
      await _pump(tester, card(const SitePopup(id: 'p', imageUrl: _url, primaryLabel: 'Kayıt ol', primaryLink: AppLink(type: 'pools'))));
      expect(find.text('Kayıt ol'), findsOneWidget);
      await _pump(tester, card(const SitePopup(id: 'p', html: '<p>Yalnız metin</p>')));
      expect(find.byType(SafeHtmlText), findsOneWidget);
      final text = tester.getRect(find.byType(SafeHtmlText)), close = tester.getRect(find.byType(IconButton));
      expect(text.overlaps(close), isFalse);
    });

    testWidgets('düğme metni yoksa düğme çizilmez, görsel de bağlantı olmaz (pencere ve alt kart)', (tester) async {
      final handle = tester.ensureSemantics();
      const link = AppLink(type: 'pools');
      for (final compact in [false, true]) {
        for (final popup in const [
          SitePopup(id: 'p', title: 'Yaz', imageAlt: 'Afiş', imageUrl: _url, primaryAddress: '/havuzlar', primaryLink: link),
          SitePopup(id: 'p', imageAlt: 'Afiş', imageUrl: _url, primaryAddress: '/havuzlar', primaryLink: link),
        ]) {
          await _pump(tester, card(popup, compact: compact));
          expect(find.byType(AppButton), findsNothing);
          expect(find.text('İncele'), findsNothing);
          expect(find.ancestor(of: _image, matching: find.byType(Pressable)), findsNothing);
          // Alt metin yalnız başlık yokken okunur (site `:alt`).
          expect(find.bySemanticsLabel('Afiş'), popup.title == null ? findsOneWidget : findsNothing);
          await tester.pumpWidget(const SizedBox());
        }
      }
      // İkinci düğme kendi metniyle kalır.
      await _pump(tester, card(const SitePopup(id: 'p', title: 'Yaz', primaryLink: link, secondaryLabel: 'Takvim', secondaryLink: AppLink(type: 'events'))));
      expect(find.byType(AppButton), findsOneWidget);
      expect(find.text('Takvim'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('alt kartın adı: başlık yoksa alt metin, o da yoksa "Duyuru"', (tester) async {
      final handle = tester.ensureSemantics();
      const link = AppLink(type: 'pools');
      final l = lookupAppLocalizations(const Locale('tr'));
      for (final (alt, label) in [('Afiş', 'Afiş'), (null, l.icrPopupDialogLabel)]) {
        final repo = _Repo();
        when(() => repo.popupFor(any(), signedIn: any(named: 'signedIn'))).thenAnswer(
          (_) async => SitePopup(id: 'p', imageAlt: alt, imageUrl: _url, primaryLink: link, format: PopupFormat.bottomCard),
        );
        when(() => repo.markPopupShown(any())).thenAnswer((_) async {});
        when(() => repo.markPopupClosed(any())).thenAnswer((_) async {});
        sl
          ..allowReassignment = true
          ..registerSingleton<ContentRepository>(repo);
        addTearDown(sl.reset);
        await _pump(tester, const SizedBox(height: 800, child: PopupHost(screen: 'anasayfa', child: SizedBox.expand())));
        await tester.pump();
        expect(find.byType(SitePopupCard), findsOneWidget);
        expect(find.byType(AppButton), findsNothing);
        expect(
          find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true && w.properties.label == label),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(label), findsWidgets);
        await tester.tap(find.byType(IconButton));
        await tester.pump();
        expect(find.byType(SitePopupCard), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      handle.dispose();
    });

    testWidgets('bağlantılı afiş: alt metin ve başlık yoksa gidilen yer söylenir', (tester) async {
      final handle = tester.ensureSemantics();
      late BuildContext context;
      await _pump(tester, Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }));
      for (final (alt, title, label) in [(null, null, 'Bağlantı: Havuzlar'), (null, 'Yaz', 'Yaz'), ('Afiş', 'Yaz', 'Afiş')]) {
        showSitePopupDialog(
          context,
          SitePopup(id: 'p', title: title, imageAlt: alt, imageUrl: _url, format: PopupFormat.image, primaryAddress: '/havuzlar', primaryLink: const AppLink(type: 'pools')),
        ).ignore();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.getSemantics(find.byType(Pressable)), containsSemantics(label: label, isButton: true));
        Navigator.of(context, rootNavigator: true).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
      handle.dispose();
    });
  });

  testWidgets('görsel banner: alt, metin, sonra gidilen yer; bağlantısızda "Duyuru"', (tester) async {
    final handle = tester.ensureSemantics();
    const link = AppLink(type: 'pools');
    for (final (banner, label) in const [
      (SiteBanner(id: 'b', kind: SiteBannerKind.image, imageUrl: _url, link: link, linkAddress: '/havuzlar', linkLabel: 'Git'), 'Bağlantı: Havuzlar'),
      (SiteBanner(id: 'b', kind: SiteBannerKind.image, imageUrl: _url, link: link, linkAddress: '/havuzlar', text: 'Yaz'), 'Yaz'),
      (SiteBanner(id: 'b', kind: SiteBannerKind.image, imageUrl: _url, imageAlt: 'Afiş', text: 'Yaz'), 'Afiş'),
      (SiteBanner(id: 'b', kind: SiteBannerKind.image, imageUrl: _url), 'Duyuru'),
    ]) {
      _register(banners: [banner]);
      await _pump(tester, const HomeSiteBanners());
      expect(find.bySemanticsLabel(label), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });

  // Ana sayfada şerit üstte, görsel sayfa sonunda (site: BANNER bloğunun yeri); slider'ın altında ikinci slider gibi durmaz.
  testWidgets('ana sayfa parçaları: images:false yalnız şerit, strips:false yalnız görsel; görsel kırpılmaz', (tester) async {
    final handle = tester.ensureSemantics();
    const banners = [
      SiteBanner(id: 's', kind: SiteBannerKind.strip, text: 'Şerit metni'),
      SiteBanner(id: 'g', kind: SiteBannerKind.image, imageUrl: _url, imageAlt: 'Afiş'),
    ];
    _register(banners: banners);
    await _pump(tester, const HomeSiteBanners(images: false));
    expect(find.text('Şerit metni'), findsOneWidget);
    expect(find.bySemanticsLabel('Afiş'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    _register(banners: banners);
    await _pump(tester, const HomeSiteBanners(strips: false));
    expect(find.text('Şerit metni'), findsNothing);
    expect(find.bySemanticsLabel('Afiş'), findsOneWidget);
    final image = tester.widget<CachedNetworkImage>(_image);
    expect(image.fit, BoxFit.fitWidth);
    expect(find.ancestor(of: _image, matching: find.byType(AspectRatio)), findsNothing);
    handle.dispose();
  });
}

// GK-113 üst şerit kaydırma ve kayan yazı (sözleşme `mobil-banner.md` §2.5, site `bannerKaydirma.ts` + `AppUstSerit.vue`):
// KAYAR listede, SABIT/GIZLENIR listenin üstünde; GIZLENIR aşağı kaydırınca gizlenir, yukarıda döner; kayan yazı durdurulur,
// hareketi azaltta kaymaz ve tam görünür, ekran okuyucu metni bir kez okur.
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/content/banner_scroll.dart';
import 'package:bbb_genclik_kulubu_app/features/content/view_model/home_site_content_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/home_site_banners.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements ContentRepository {}

const _long = 'Yüzme havuzu bakım nedeniyle 28 Aralık Pazartesi günü kapalıdır; spor okulu dersleri bir sonraki hafta telafi edilir.';

void _register(List<SiteBanner> banners) {
  final repo = _Repo();
  when(repo.banners).thenAnswer((_) async => Success(banners));
  when(() => repo.dismissBanner(any())).thenAnswer((_) async {});
  sl.allowReassignment = true;
  sl.registerSingleton<ContentRepository>(repo);
  addTearDown(sl.reset);
}

/// Ana sayfa düzeni: kapsam + üst bölge + liste (başta KAYAR şeritler, ardından uzun içerik).
Future<void> _pumpHome(WidgetTester tester, {bool disableAnimations = false, bool images = true}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations, padding: const EdgeInsets.only(top: 24)),
        child: child!,
      ),
      home: Scaffold(
        body: HomeSiteBannersScope(
          child: HomePinnedStrips(
            builder: (context) => ListView(
              key: const ValueKey('list'),
              children: [
                HomeSiteBanners(images: images),
                for (var i = 0; i < 30; i++) SizedBox(height: 80, child: Text('Satır $i')),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

bool _inPinned(WidgetTester tester, String text) =>
    find.descendant(of: find.byKey(const ValueKey('banner-pinned')), matching: find.text(text)).evaluate().isNotEmpty;

double _hidingFactor(WidgetTester tester) => tester.widget<AnimatedAlign>(find.byKey(const ValueKey('banner-hiding'))).heightFactor!;

void main() {
  group('BannerScroll (site bannerKaydirma.ts)', () {
    test('tepede hep görünür; aşağı ≥8 gizler, yukarı ≥8 açar; kısa adımda durum korunur; odakta gizlenmez', () {
      bool h({bool hidden = false, required double prev, required double cur, double top = 40, bool focused = false}) =>
          BannerScroll.hidden(hidden: hidden, previous: prev, current: cur, top: top, focused: focused);
      expect(h(prev: 0, cur: 30, hidden: true), isFalse, reason: 'tepe');
      expect(h(prev: 100, cur: 108), isTrue);
      expect(h(prev: 108, cur: 100, hidden: true), isFalse);
      expect(h(prev: 100, cur: 105, hidden: true), isTrue);
      expect(h(prev: 100, cur: 105), isFalse);
      expect(h(prev: 100, cur: 200, focused: true), isFalse);
    });

    test('kayan yazı süresi 12–60 sn, metin boyuyla', () {
      expect(BannerScroll.marqueeDuration('kısa'), const Duration(seconds: 12));
      expect(BannerScroll.marqueeDuration('a' * 100), const Duration(seconds: 20));
      expect(BannerScroll.marqueeDuration('a' * 1000), const Duration(seconds: 60));
    });
  });

  test('HomeBannersViewModel: bölgeler panel sırasını korur', () async {
    _register(const [
      SiteBanner(id: 'a', kind: SiteBannerKind.strip, text: 'A', scroll: SiteBannerScroll.fixed),
      SiteBanner(id: 'b', kind: SiteBannerKind.strip, text: 'B', scroll: SiteBannerScroll.hides),
      SiteBanner(id: 'c', kind: SiteBannerKind.strip, text: 'C'),
      SiteBanner(id: 'd', kind: SiteBannerKind.strip, text: 'D', scroll: SiteBannerScroll.fixed),
    ]);
    final vm = HomeBannersViewModel(sl<ContentRepository>());
    await vm.load();
    expect(vm.hidingStrips.map((b) => b.id), ['b']);
    expect(vm.fixedStrips.map((b) => b.id), ['a', 'd']);
    expect(vm.scrollingStrips.map((b) => b.id), ['c']);
    vm.dispose();
  });

  testWidgets('KAYAR listede kayar; SABIT üstte yerinde kalır, liste altından başlar', (tester) async {
    _register(const [
      SiteBanner(id: 'k', kind: SiteBannerKind.strip, text: 'Kayan şerit'),
      SiteBanner(id: 's', kind: SiteBannerKind.strip, text: 'Sabit şerit', scroll: SiteBannerScroll.fixed),
    ]);
    await _pumpHome(tester);
    expect(_inPinned(tester, 'Sabit şerit'), isTrue);
    expect(_inPinned(tester, 'Kayan şerit'), isFalse);
    expect(find.text('Kayan şerit'), findsOneWidget);
    final fixedTop = tester.getTopLeft(find.text('Sabit şerit')).dy;
    expect(fixedTop, greaterThan(24), reason: 'üst güvenli alan korunur');
    expect(tester.getTopLeft(find.byKey(const ValueKey('list'))).dy, greaterThan(tester.getBottomLeft(find.text('Sabit şerit')).dy),
        reason: 'içerik şeridin altından başlar, üstüne binmez');

    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Sabit şerit')).dy, fixedTop);
    expect(find.text('Kayan şerit'), findsNothing, reason: 'KAYAR içerikle yukarı çıktı');
    expect(tester.takeException(), isNull);
  });

  testWidgets('GIZLENIR aşağı kaydırınca gizlenir (okunmaz), yukarı kaydırınca döner; SABIT yerinde', (tester) async {
    _register(const [
      SiteBanner(id: 'g', kind: SiteBannerKind.strip, text: 'Gizlenen şerit', scroll: SiteBannerScroll.hides),
      SiteBanner(id: 's', kind: SiteBannerKind.strip, text: 'Sabit şerit', scroll: SiteBannerScroll.fixed),
    ]);
    final handle = tester.ensureSemantics();
    await _pumpHome(tester);
    expect(_hidingFactor(tester), 1);
    expect(find.semantics.byLabel('Gizlenen şerit'), findsOne);

    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(_hidingFactor(tester), 0);
    expect(find.semantics.byLabel('Gizlenen şerit'), findsNothing);
    expect(find.text('Sabit şerit').hitTestable(), findsOneWidget);

    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(_hidingFactor(tester), 1, reason: 'yukarı kaydırınca hemen döner');
    handle.dispose();
  });

  testWidgets('ekran okuyucu açıkken GIZLENIR gizlenmez', (tester) async {
    _register(const [SiteBanner(id: 'g', kind: SiteBannerKind.strip, text: 'Gizlenen şerit', scroll: SiteBannerScroll.hides)]);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pumpHome(tester);
    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(_hidingFactor(tester), 1);
  });

  testWidgets('kayan yazı akar; ikinci kopya okunmaz, metin bir kez ve tam okunur; düğme ve dokunuş durdurur', (tester) async {
    _register(const [SiteBanner(id: 'm', kind: SiteBannerKind.strip, text: _long, marquee: true, look: SiteBannerLook.warning)]);
    final handle = tester.ensureSemantics();
    await _pumpHome(tester);
    final copy = find.byKey(const ValueKey('banner-marquee-copy'));
    expect(copy, findsOneWidget);
    expect(find.semantics.byLabel(_long), findsOne, reason: 'tam metin tek düğümde, kopya okunmaz');
    expect(tester.getSemantics(find.byKey(const ValueKey('banner-marquee'))), containsSemantics(label: _long, isLiveRegion: true));

    final x0 = tester.getTopLeft(copy).dx;
    await tester.pump(const Duration(seconds: 2));
    final x1 = tester.getTopLeft(copy).dx;
    expect(x1, lessThan(x0), reason: 'sağdan sola akar');

    final pause = find.byKey(const ValueKey('banner-marquee-pause'));
    expect(find.byTooltip('Kayan yazıyı durdur'), findsOneWidget);
    expect(tester.getSize(pause).height, greaterThanOrEqualTo(48));
    await tester.tap(pause);
    await tester.pump();
    final x2 = tester.getTopLeft(copy).dx;
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getTopLeft(copy).dx, x2, reason: 'durdu');
    expect(find.byTooltip('Kayan yazıyı devam ettir'), findsOneWidget);

    await tester.tap(pause);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(copy).dx, lessThan(x2), reason: 'devam etti');

    await tester.tap(find.byKey(const ValueKey('banner-marquee')));
    await tester.pump();
    final x3 = tester.getTopLeft(copy).dx;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(copy).dx, x3, reason: 'metne dokununca durur');
    handle.dispose();
  });

  testWidgets('kayan yazı görünmezken akmaz; durdurulan şerit geri gelince durmuş kalır', (tester) async {
    _register(const [SiteBanner(id: 'uzak', kind: SiteBannerKind.strip, text: _long, marquee: true)]);
    await _pumpHome(tester, images: false); // ana sayfadaki şerit bölümü (görseller ayrı bölümde)
    expect(tester.binding.transientCallbackCount, 1);
    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0, reason: 'listeden çıkan şerit kare üretmez');

    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, 1500));
    // Kaydırma durulsun (süren kaydırmada dokunuş yalnız kaydırmayı durdurur); şerit akarken pumpAndSettle bitmez.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 1, reason: 'geri gelince yeniden akar');
    await tester.tap(find.byKey(const ValueKey('banner-marquee-pause')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, -1500));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, 1500));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Kayan yazıyı devam ettir'), findsOneWidget);
  });

  testWidgets('GIZLENIR kayan yazı gizliyken akmaz', (tester) async {
    _register(const [SiteBanner(id: 'gk', kind: SiteBannerKind.strip, text: _long, marquee: true, scroll: SiteBannerScroll.hides)]);
    await _pumpHome(tester);
    await tester.drag(find.byKey(const ValueKey('list')), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(_hidingFactor(tester), 0);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('hareketi azalt: kaymaz, kopya ve durdur düğmesi yok, metin tamamıyla görünür', (tester) async {
    _register(const [SiteBanner(id: 'm', kind: SiteBannerKind.strip, text: _long, marquee: true)]);
    await _pumpHome(tester, disableAnimations: true);
    expect(find.byKey(const ValueKey('banner-marquee')), findsNothing);
    expect(find.byKey(const ValueKey('banner-marquee-copy')), findsNothing);
    expect(find.byKey(const ValueKey('banner-marquee-pause')), findsNothing);
    final text = tester.widget<Text>(find.text(_long));
    expect(text.maxLines, isNull, reason: 'kırpılmaz, gerekirse çok satır');
    expect(tester.getSize(find.text(_long)).height, greaterThan(30), reason: 'uzun metin satırlara kırılır');
    expect(tester.binding.transientCallbackCount, 0, reason: 'süren animasyon yok');
  });

  // Ana sayfa KAYAR şeridi selamın üstünde çizer; varken güvenli alan şeritte, başlık yalnız kendi boşluğunu alır.
  testWidgets('hasScrollingStrips: KAYAR şerit varken true, SABIT sayılmaz, kapatılınca false', (tester) async {
    _register(const [
      SiteBanner(id: 'k', kind: SiteBannerKind.strip, text: 'Kayan şerit', dismissible: true),
      SiteBanner(id: 's', kind: SiteBannerKind.strip, text: 'Sabit şerit', scroll: SiteBannerScroll.fixed),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: HomeSiteBannersScope(
            child: HomePinnedStrips(
              builder: (context) => ListView(
                children: [
                  const HomeSiteBanners(images: false),
                  Text(HomeSiteBannersScope.hasScrollingStrips(context) ? 'şerit var' : 'şerit yok'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('şerit var'), findsOneWidget);
    final strip = find.ancestor(of: find.text('Kayan şerit'), matching: find.byType(Material)).first;
    await tester.tap(find.descendant(of: strip, matching: find.byType(IconButton)));
    await tester.pump();
    expect(find.text('Kayan şerit'), findsNothing);
    expect(find.text('şerit yok'), findsOneWidget, reason: 'yalnız SABIT kaldı; o listenin dışında');
  });
}

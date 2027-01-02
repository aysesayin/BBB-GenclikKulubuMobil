import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/theme/theme_strip.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/theme_strip_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/widgets/home_theme_strip.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/widgets/strip_painters.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/widgets/strip_text.dart';
import 'package:bbb_genclik_kulubu_app/features/theme_strip/widgets/theme_strip_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strip_fixtures.dart';

void main() {
  setUpAll(loadNunito);

  Future<void> pump(
    WidgetTester t,
    Widget child, {
    double width = 390,
    double scale = 1,
    TextDirection direction = TextDirection.ltr,
    ThemeData? theme,
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900), textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: direction,
            child: Material(child: ListView(children: [child])),
          ),
        ),
      ),
    );
  }

  Size size(WidgetTester t) => t.getSize(find.byType(ThemeStripView));
  List<StripSidePainter> sides(WidgetTester t) => [
    for (final e in t.widgetList<CustomPaint>(find.byType(CustomPaint)))
      if (e.painter case final StripSidePainter p) p,
  ];
  Color ground(WidgetTester t) =>
      t.widget<ColoredBox>(find.descendant(of: find.byType(ThemeStripView), matching: find.byType(ColoredBox)).first).color;
  String texts(WidgetTester t) => [for (final w in t.widgetList<StripText>(find.byType(StripText))) w.text].join('|');

  testWidgets('29 Ekim: metin eksiksiz, sitedeki gibi iki satır; ay yıldız dar şeritte yalnız solda', (t) async {
    final strip = catalogStrip('29-ekim', title: '29 Ekim Cumhuriyet Bayramı kutlu olsun');
    await pump(t, ThemeStripView(strip: strip));
    expect(size(t), const Size(390, 72));
    expect([for (final p in sides(t)) p.right], [false]);
    expect(texts(t), '29 Ekim Cumhuriyet Bayramı kutlu olsun');
    await pump(t, ThemeStripView(strip: strip), width: 768);
    expect([for (final p in sides(t)) p.right], [false, true]);
    expect(size(t).height, 72);
  });

  testWidgets('10 Kasım ve 18 Mart: iki satır ve alt satır, yaklaşık 83 yükseklik; süs yan alanın tabanına kadar', (t) async {
    for (final (code, title, sub, color) in [
      ('10-kasim', '10 Kasım: saygı, özlem ve minnetle anıyoruz', '1881 – 193∞', 0xFF111417),
      ('18-mart', '18 Mart Çanakkale Zaferi ve Şehitleri Anma Günü', 'Saygı ve minnetle anıyoruz', 0xFF1F2A2E),
    ]) {
      await pump(t, ThemeStripView(strip: catalogStrip(code, title: title, subtitle: sub)));
      expect(size(t).height, closeTo(83, 2), reason: code);
      expect(ground(t), Color(color));
      final side = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is StripSidePainter);
      expect(t.getBottomLeft(side), t.getBottomLeft(find.byType(ThemeStripView)));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('metin boş: 72 yükseklik, iki yanda süs; süs de yoksa 8 birimlik çizgi; yalnız alt satır', (t) async {
    await pump(t, ThemeStripView(strip: catalogStrip('23-nisan')));
    expect((size(t).height, sides(t).length, texts(t)), (72, 2, ''));
    await pump(t, ThemeStripView(strip: catalogStrip('15-temmuz')));
    expect((size(t).height, sides(t).length), (8, 0));
    await pump(t, ThemeStripView(strip: catalogStrip('15-temmuz', subtitle: 'Anıyoruz')));
    expect((size(t).height, sides(t).length, texts(t)), (72, 0, 'Anıyoruz'));
  });

  testWidgets('uzun metin: 320 genişlik ve yazı 2.0 iken şerit uzar, taşma ve kesme yok', (t) async {
    final title = 'Gençlik Haftası kutlu olsun sevgili gençler '.padRight(80, 'a b ').substring(0, 80);
    final sub = 'Bütün tesislerimizde etkinlikler sizi bekliyor '.padRight(120, 'c d ').substring(0, 120);
    final strip = ThemeStrip.parse(themeJson(title: title, subtitle: sub))!;
    for (final width in [320.0, 640.0]) {
      for (final scale in [1.0, 2.0]) {
        await pump(t, ThemeStripView(strip: strip), width: width, scale: scale);
        expect(t.takeException(), isNull);
        expect(texts(t), '${title.trim()}|${sub.trim()}');
        for (final r in t.renderObjectList<RenderBox>(find.byType(RichText))) {
          expect(r.size.width, lessThanOrEqualTo(width - 68));
        }
      }
    }
  });

  testWidgets('bant görseli: yalnız görsel, 800 boyunda istenir', (t) async {
    final strip = ThemeStrip.parse(themeJson(title: 'x', band: '/api/v1/medya/7/icerik?boy=1600'))!;
    await pump(t, ThemeStripView(strip: strip));
    expect(size(t).height, 32);
    expect((sides(t).length, texts(t)), (0, ''));
    final url = Uri.parse(t.widget<CachedNetworkImage>(find.byType(CachedNetworkImage)).imageUrl);
    expect((url.path, url.query), ('/api/v1/medya/7/icerik', 'boy=800'));
  });

  testWidgets('mahya: genişliğe göre yazı, etiketi çizilenle aynı; girilen metin yok sayılır', (t) async {
    final handle = t.ensureSemantics();
    await pump(t, ThemeStripView(strip: catalogStrip('ramazan-ayi', title: 'başka')));
    expect(find.bySemanticsLabel('Hoş geldin Ramazan'), findsOneWidget);
    expect((texts(t), size(t).height), ('', 72));
    await pump(t, ThemeStripView(strip: catalogStrip('ramazan-bayrami')));
    expect(find.bySemanticsLabel('İyi bayramlar'), findsOneWidget);
    await pump(t, ThemeStripView(strip: catalogStrip('ramazan-bayrami', subtitle: 'Alt')), width: 768);
    expect(find.bySemanticsLabel('Ramazan Bayramınız mübarek olsun'), findsOneWidget);
    expect(size(t).height, greaterThan(72));
    handle.dispose();
  });

  testWidgets('ekran okuyucu: yalnız metinler, Türkçe olarak; süs okunmaz', (t) async {
    final handle = t.ensureSemantics();
    await pump(t, ThemeStripView(strip: catalogStrip('10-kasim', title: 'Anıyoruz', subtitle: '1881 – 193∞')));
    expect(find.bySemanticsLabel('Anıyoruz'), findsOneWidget);
    final sub = t.getSemantics(find.bySemanticsLabel('1881 – 193∞'));
    expect(sub.attributedLabel.attributes, isNotEmpty);
    expect(find.semantics.byPredicate((n) => n.label.isNotEmpty), findsNWidgets(2));
    await pump(t, ThemeStripView(strip: catalogStrip('23-nisan')));
    expect(find.semantics.byPredicate((n) => n.label.isNotEmpty), findsNothing);
    handle.dispose();
  });

  testWidgets('sağdan sola dilde ve koyu temada aynı çizilir', (t) async {
    final strip = catalogStrip('29-ekim', title: 'Kutlu olsun');
    await pump(t, ThemeStripView(strip: strip));
    final (ltr, color) = (t.getTopLeft(find.byType(StripText)), ground(t));
    await pump(t, ThemeStripView(strip: strip), direction: TextDirection.rtl, theme: AppTheme.dark);
    expect((t.getTopLeft(find.byType(StripText)), ground(t)), (ltr, color));
    expect(sides(t).single.right, isFalse);
  });

  group('ana sayfadaki yeri', () {
    ThemeStrip? answer;
    late ThemeStripController controller;

    Future<void> setUpController(WidgetTester t) async {
      SharedPreferences.setMockInitialValues({});
      controller = ThemeStripController(await CacheStore.create(), fetch: () async => Success(answer));
      await sl.reset();
      sl.registerSingleton<ThemeStripController>(controller);
      addTearDown(sl.reset);
    }

    testWidgets('tema yokken yer kaplamaz; sayfa açıkken gelen tema sayfa gizlenince yerleşir', (t) async {
      answer = null;
      await setUpController(t);
      Widget home({required bool visible}) => TickerMode(enabled: visible, child: const HomeThemeStrip());
      await pump(t, home(visible: true));
      expect(t.getSize(find.byType(HomeThemeStrip, skipOffstage: false)).height, 0);
      answer = catalogStrip('23-nisan');
      await controller.refresh();
      await t.pump();
      expect(find.byType(ThemeStripView), findsNothing);
      await pump(t, home(visible: false));
      await t.pump();
      expect(find.byType(ThemeStripView), findsOneWidget);
      await pump(t, home(visible: true));
      expect(find.byType(ThemeStripView), findsOneWidget);
    });

    testWidgets('içerik gelmeden (iskelet) gelen tema hemen çizilir', (t) async {
      answer = catalogStrip('23-nisan');
      await setUpController(t);
      await pump(t, const HomeThemeStrip(live: false));
      await controller.refresh();
      await t.pump();
      expect(find.byType(ThemeStripView), findsOneWidget);
    });
  });
}

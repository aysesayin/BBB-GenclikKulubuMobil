import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_hero_scene.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/services_icons.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/widgets/story_art.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/widgets/story_widgets.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _app(StorySlide slide, {bool dark = false}) => MaterialApp(
  theme: dark ? AppTheme.dark : AppTheme.light,
  locale: const Locale('tr'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: StoryBackdrop(slide: slide)),
);

StorySlide _slide(String art, {String motif = '', String stamp = '', String? imageUrl}) =>
    StorySlide(id: 's-$art-$motif', title: 'Başlık', art: art, motif: motif, stamp: stamp, imageUrl: imageUrl);

void main() {
  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(393, 852);
    view.devicePixelRatio = 1;
  });
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.views.first.resetPhysicalSize());

  String? heroScene(WidgetTester tester) {
    final scenes = tester.widgetList<HomeHeroScene>(find.byType(HomeHeroScene));
    return scenes.isEmpty ? null : scenes.single.scene;
  }

  testWidgets('her tür kendi nesnesini çizer; açık ve koyu temada taşma yok', (tester) async {
    for (final dark in [false, true]) {
      // Fırsat: kategorisine göre kupon, üstünde indirim.
      // Fırsat: iş ortağı, logo kısaltması, kategori, indirim, son gün ve kullanım koçanı.
      await tester.pumpWidget(
        _app(
          StorySlide(
            id: 'firsat-1',
            title: 'Fırsat',
            art: 'deal',
            motif: 'ALISVERIS',
            stamp: '%5',
            label: 'FURPA',
            logo: 'FRP',
            icon: 'bag',
            usage: 'qr',
            endsAt: DateTime(2027, 6, 30, 23, 59),
          ),
          dark: dark,
        ),
      );
      await tester.pump();
      for (final text in ['FURPA', 'FRP', 'Alışveriş', '%5', 'Son gün: 30 Haziran', 'Kasada okut']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      // Kodla kullanılan, logosuz: adın ilk harfleri ve "İndirim kodu".
      await tester.pumpWidget(_app(const StorySlide(id: 'firsat-2', title: 'Fırsat', art: 'deal', stamp: '10 ₺', label: 'BKM Kitap', usage: 'code'), dark: dark));
      await tester.pump();
      for (final text in ['BKM', '10 ₺', 'İndirim kodu']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }

      // Kurs: ders kartı: dal ikonu, kurs adı, ders günleri (dolu), saat ve yaş aralığı. Her dal aynı kart.
      for (final (branch, icon) in [('yuzme', SvcIcons.swim), ('gures', SvcIcons.wrestling), ('cimnastik', SvcIcons.gymnastics)]) {
        await tester.pumpWidget(
          _app(
            StorySlide(
              id: 'kurs-$branch',
              title: 'Kurs',
              art: 'registration',
              motif: branch,
              stamp: '08:00–10:00',
              label: 'Spor Okulu',
              weekdays: const [2, 4],
              minAge: 6,
              maxAge: 13,
            ),
            dark: dark,
          ),
        );
        await tester.pump();
        expect(heroScene(tester), isNull, reason: branch);
        expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == icon), findsOneWidget, reason: branch);
        for (final text in ['Spor Okulu', '08:00–10:00', '6–13 yaş']) {
          expect(find.text(text), findsOneWidget, reason: '$branch: $text');
        }
        // Haftanın 7 günü: Pazartesi … Pazar (P S Ç P C C P).
        expect(find.text('Ç'), findsOneWidget);
        expect(find.text('P'), findsNWidgets(3));
      }
      // Farklı saatlerde gruplar: en erken–en geç, "arası".
      await tester.pumpWidget(
        _app(const StorySlide(id: 'kurs-cok', title: 'Kurs', art: 'registration', motif: 'okculuk', stamp: '09:00–17:00', manySlots: true), dark: dark),
      );
      await tester.pump();
      expect(find.text('09:00–17:00 arası'), findsOneWidget);

      // Etkinlik: bilet: haftanın günü, gün, ay, kategori ve saat.
      await tester.pumpWidget(
        _app(
          StorySlide(
            id: 'etkinlik-1',
            title: 'Etkinlik',
            art: 'event',
            motif: 'DOGA_YURUYUSU',
            stamp: '19',
            label: 'Doğa Yürüyüşü',
            startsAt: DateTime(2026, 12, 19, 10),
          ),
          dark: dark,
        ),
      );
      await tester.pump();
      for (final text in ['CMT', '19', 'ARA', 'Doğa Yürüyüşü', '10:00']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }

      // Haber: gazete kupürü; duyuru: pano notu (tarihli).
      await tester.pumpWidget(_app(StorySlide(id: 'h', title: 'Haber', art: 'news', publishedAt: DateTime(2026, 12, 14)), dark: dark));
      await tester.pump();
      expect(find.text('Haber'), findsOneWidget);
      expect(find.text('14 Aralık'), findsOneWidget);
      await tester.pumpWidget(_app(_slide('announcement'), dark: dark));
      await tester.pump();
      expect(find.text('Duyuru'), findsOneWidget);
    }
  });

  testWidgets('türsüz (eski) segment tema zeminini çizer', (tester) async {
    await tester.pumpWidget(_app(const StorySlide(id: 'eski', title: 'Eski hikâye', theme: 'buan')));
    await tester.pump();
    expect(find.byType(StoryArt), findsNothing);
    expect(find.byType(SvgArt), findsWidgets);
  });

  testWidgets('yüklenmiş görsel varsa ağdan istenir, gelene dek türün sahnesi görünür', (tester) async {
    await tester.pumpWidget(_app(_slide('deal', motif: 'KITAP', stamp: '%10', imageUrl: 'https://live.test/medya/x/icerik')));
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'CachedNetworkImage'), findsOneWidget);
    expect(find.text('%10'), findsOneWidget);
  });
}

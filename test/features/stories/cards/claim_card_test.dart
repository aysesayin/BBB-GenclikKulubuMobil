import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/widgets/story_art.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _app(StorySlide slide, {bool dark = false, String lang = 'tr'}) => MaterialApp(
  theme: dark ? AppTheme.dark : AppTheme.light,
  locale: Locale(lang),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: StoryArt(slide: slide)),
);

StorySlide _slide({
  int count = 2,
  String usage = 'code',
  String label = 'FURPA',
  String stamp = '%5',
  DateTime? endsAt,
}) => StorySlide(
  id: 'kupon-$count-$usage',
  title: 'Tüm ürünlerde indirim',
  tag: 'app.claim',
  art: 'claim',
  label: label,
  logo: 'FRP',
  stamp: stamp,
  usage: usage,
  count: count,
  endsAt: endsAt ?? DateTime(2026, 12, 15 + count, 23, 59),
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(393, 852);
    view.devicePixelRatio = 1;
  });
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.views.first.resetPhysicalSize());

  Future<void> pump(WidgetTester tester, StorySlide slide, {bool dark = false, String lang = 'tr'}) async {
    await tester.pumpWidget(_app(slide, dark: dark, lang: lang));
    await tester.pump();
    // Taşma (RenderFlex overflow) test hatası olarak yakalanır.
    expect(tester.takeException(), isNull);
  }

  testWidgets('kupon kartı: iş ortağı, indirim, kullanım ve aciliyet şeridi; açık ve koyu temada taşma yok', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      // Kodla kullanılan, iki gün kalan: "Son 2 gün" ve son gün.
      await pump(tester, _slide(), dark: dark);
      for (final text in ['FURPA', 'FRP', 'Henüz kullanmadın', '%5', 'İndirim kodu', 'Son 2 gün', '17 Aralık']) {
        expect(find.text(text), findsOneWidget, reason: '$dark: $text');
      }
      expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.clock), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.tag), findsOneWidget);

      // Kasada okutulan, bugün biten: "Bugün bitiyor" ve saat.
      await pump(tester, _slide(count: 0, usage: 'qr'), dark: dark);
      for (final text in ['Kasada okut', 'Bugün bitiyor', '23:59']) {
        expect(find.text(text), findsOneWidget, reason: '$dark: $text');
      }
      expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.qr), findsOneWidget);

      // Yarın biten.
      await pump(tester, _slide(count: 1), dark: dark);
      expect(find.text('Yarın bitiyor'), findsOneWidget);

      // Uzun ad ve indirim: kısalır ya da küçülür, taşmaz.
      await pump(
        tester,
        _slide(
          count: 7,
          label: 'Bursa Büyükşehir Belediyesi Kitap ve Kırtasiye Mağazası',
          stamp: '%50 + 100 ₺ indirim',
        ),
        dark: dark,
      );
      expect(find.text('Son 7 gün'), findsOneWidget);
    }
  });

  testWidgets('İngilizce şerit', (tester) async {
    await pump(tester, _slide(count: 0), lang: 'en');
    expect(find.text('Ends today'), findsOneWidget);
    expect(find.text('Not used yet'), findsOneWidget);
    await pump(tester, _slide(count: 3), lang: 'en');
    expect(find.text('Last 3 days'), findsOneWidget);
  });
}

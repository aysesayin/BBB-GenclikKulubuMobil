import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/services_icons.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/widgets/story_art.dart';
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
  home: Scaffold(body: StoryArt(slide: slide)),
);

/// Kartın gösterdiği an: [left] kalan süre, [offered] teklif anından bu yana geçen (null → çubuk yok).
StorySlide _slide({
  required Duration left,
  Duration? offered,
  String title = 'Yüzme Kursu – 5. Dönem',
  String place = 'Fethiye Havuzu',
  String group = 'Salı-Perşembe 17:00',
  String motif = 'yuzme',
}) {
  final now = DateTime.now();
  return StorySlide(
    id: 'teklif-1',
    title: title,
    art: 'waitlist',
    motif: motif,
    place: place,
    stamp: group,
    endsAt: now.add(left).toUtc(),
    publishedAt: offered == null ? null : now.subtract(offered).toUtc(),
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('tr'));
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(393, 852);
    view.devicePixelRatio = 1;
  });
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.views.first.resetPhysicalSize());

  double? bar(WidgetTester tester) {
    final bars = tester.widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox));
    return bars.isEmpty ? null : bars.single.widthFactor;
  }

  testWidgets(
    'yer açıldı kartı: başlık, program, tesis ve grup, kalan süre, son onay ve süre çubuğu; iki temada taşma yok',
    (tester) async {
      for (final dark in [false, true]) {
        // 23,5 saat kaldı, teklif 24,5 saat önce yapıldı: çubuğun ~%49'u dolu.
        await tester.pumpWidget(
          _app(
            _slide(left: const Duration(hours: 23, minutes: 30), offered: const Duration(hours: 24, minutes: 30)),
            dark: dark,
          ),
        );
        await tester.pump();
        for (final text in [
          'SANA YER AÇILDI',
          'Yüzme Kursu – 5. Dönem',
          'Fethiye Havuzu · Salı-Perşembe 17:00',
          '23',
          'saat kaldı',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        expect(find.textContaining(RegExp(r'^Son onay: (bugün|yarın) \d\d:\d\d$')), findsOneWidget);
        expect(bar(tester), closeTo(.49, .01));
        // Onay işareti ve dalın ikonu.
        expect(
          tester.widgetList<AppIcon>(find.byType(AppIcon)).map((i) => i.path),
          containsAll([AppIcons.check, SvcIcons.swim]),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('gün, dakika ve süresi geçmiş; teklif anı yoksa çubuk yok; uzun metinler taşmaz', (tester) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(_app(_slide(left: const Duration(days: 3, hours: 2)), dark: dark));
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      expect(find.text('gün kaldı'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Son onay: \d+ [A-ZŞ][a-zığü]+ \d\d:\d\d$')), findsOneWidget);
      expect(bar(tester), isNull);

      await tester.pumpWidget(_app(_slide(left: const Duration(minutes: 45, seconds: 30)), dark: dark));
      await tester.pump();
      expect(find.text('45'), findsOneWidget);
      expect(find.text('dakika kaldı'), findsOneWidget);

      // Süresi geçmiş: "Süre doldu", çubuk boş.
      await tester.pumpWidget(
        _app(
          _slide(left: const Duration(minutes: -5), offered: const Duration(hours: 10)),
          dark: dark,
        ),
      );
      await tester.pump();
      expect(find.text('Süre doldu'), findsOneWidget);
      expect(bar(tester), 0);

      // Uzun program ve tesis adı, dalı bilinmeyen (konum ikonu): taşma yok, kısaltılır.
      await tester.pumpWidget(
        _app(
          _slide(
            left: const Duration(hours: 5, minutes: 30),
            offered: const Duration(hours: 1),
            title:
                'Acemler BUSKİ Spor Tesisleri – Artistik Cimnastik Spor Okulu – İleri Seviye Yetişkin Grubu – 5. Dönem',
            place: 'Hüdavendigar Kent Parkı Kapalı Yüzme Havuzu ve Spor Kompleksi',
            group: 'Pazartesi-Çarşamba-Cuma 18:00-19:30 Grubu',
            motif: '',
          ),
          dark: dark,
        ),
      );
      await tester.pump();
      expect(find.text('5'), findsOneWidget);
      expect(tester.widgetList<AppIcon>(find.byType(AppIcon)).map((i) => i.path), contains(AppIcons.pin));
      expect(tester.takeException(), isNull);
    }
  });
}

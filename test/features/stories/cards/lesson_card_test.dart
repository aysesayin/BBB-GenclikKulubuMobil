import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/services_icons.dart';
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

StorySlide _lesson(DateTime start, {DateTime? end, String motif = 'cimnastik', String title = 'Cimnastik Spor Okulu – 5. Dönem'}) =>
    StorySlide(
      id: 'ders-a-${start.millisecondsSinceEpoch}',
      title: title,
      art: 'lesson',
      motif: motif,
      label: 'Cimnastik Spor Okulu',
      place: 'Acemler BUSKİ Spor Tesisleri',
      startsAt: start,
      endsAt: end ?? start.add(const Duration(hours: 1)),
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

  bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  testWidgets('sıradaki ders: gün ve tarih, saat aralığı, dal ikonu, program, tesis ve kalan süre; açık ve koyu temada taşma yok', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      // ~2 saat sonra (gece yarısını geçerse yarın).
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day, now.hour, now.minute).add(const Duration(hours: 2, minutes: 11));
      await tester.pumpWidget(_app(_lesson(start), dark: dark));
      await tester.pump();
      final day = sameDay(start, now) ? 'Bugün' : 'Yarın';
      for (final text in [
        trUpper(day),
        Fmt.pattern('MMMMEEEEd', 'tr').format(start),
        '${Fmt.time(start)}–${Fmt.time(start.add(const Duration(hours: 1)))}',
        'Cimnastik Spor Okulu – 5. Dönem',
        'Acemler BUSKİ Spor Tesisleri',
        '2 sa sonra',
      ]) {
        expect(find.text(text), findsOneWidget, reason: '$dark: $text');
      }
      expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == SvcIcons.gymnastics), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.pin), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Üç gün sonra sabah: haftanın günü (tam adı) ve gün sayısı; uzun adlar kısalır, taşmaz. Dal `tenis` → tenis ikonu.
      final later = DateTime(now.year, now.month, now.day + 3, 9);
      await tester.pumpWidget(
        _app(
          _lesson(
            later,
            motif: 'tenis',
            title: 'Merinos Tenis Kortları – Yetişkin Tenis Kursu İleri Seviye Akşam Grubu – 2026-2027 Kış Dönemi',
          ),
          dark: dark,
        ),
      );
      await tester.pump();
      expect(find.text(trUpper(Fmt.pattern('EEEE', 'tr').format(later))), findsOneWidget);
      expect(find.text(Fmt.dayMonth(later, 'tr')), findsOneWidget);
      expect(find.text('3 gün sonra'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.tennis), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Program adı yoksa kategori.
      await tester.pumpWidget(_app(_lesson(later, title: ''), dark: dark));
      await tester.pump();
      expect(find.text('Cimnastik Spor Okulu'), findsOneWidget);

      // Ders sürüyor: "Şimdi"; yarım saat içinde: dakika.
      final running = now.subtract(const Duration(minutes: 10));
      await tester.pumpWidget(_app(_lesson(running), dark: dark));
      await tester.pump();
      expect(find.text('Şimdi'), findsOneWidget);
      final soon = now.add(const Duration(minutes: 25, seconds: 30));
      await tester.pumpWidget(_app(_lesson(soon), dark: dark));
      await tester.pump();
      expect(find.text('25 dk sonra'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('İngilizce: gün ve kalan süre yerelleşir', (tester) async {
    final now = DateTime.now();
    final later = DateTime(now.year, now.month, now.day + 3, 18);
    await tester.pumpWidget(_app(_lesson(later), lang: 'en'));
    await tester.pump();
    expect(find.text('in 3 days'), findsOneWidget);
    expect(find.text('18:00–19:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

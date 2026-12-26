// GK-121 sayfa üstü slider (sözleşme `mobil-slider.md`): atama yokken / hatada iz bırakmaz; slaytlar, butonlar, geçiş.
import 'package:bbb_genclik_kulubu_app/core/content/slider_paths.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/page_slider.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/page_slide_card.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/page_top_slider.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements ContentRepository {}

const _pools = (label: 'Havuzları gör', link: AppLink(type: 'pools'));
const _events = (label: 'Etkinlikler', link: AppLink(type: 'events'));

const _two = PageSlider(
  slides: [
    PageSlide(
      title: 'Havuzlarda kayıtlar açık',
      kicker: 'Yaz dönemi',
      body: [(text: 'Seansını seç, ', strong: false), (text: 'yerini ayırt', strong: true)],
      tone: 2,
      actions: [_pools, _events],
    ),
    PageSlide(title: 'İkinci slayt'),
  ],
);

_Repo _register(ApiResult<PageSlider?> result) {
  final repo = _Repo();
  when(() => repo.pageSlider(any())).thenAnswer((_) async => result);
  sl
    ..allowReassignment = true
    ..registerSingleton<ContentRepository>(repo);
  addTearDown(sl.reset);
  return repo;
}

Future<void> _pump(WidgetTester tester, {String path = '/havuzlar', bool still = false, double scale = 1, double width = 360}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still, textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(body: ListView(children: [PageTopSlider(path), const Text('İçerik')])),
    ),
  );
  await tester.pump();
  await tester.pump();
}

int _index(WidgetTester tester) => tester.widget<PageSlideCard>(find.byType(PageSlideCard)).index;

void main() {
  for (final (name, result) in <(String, ApiResult<PageSlider?>)>[
    ('204', const Success(null)),
    ('hata', const Failure(NetworkException())),
  ]) {
    testWidgets('$name: hiçbir şey çizilmez, yer ayrılmaz', (tester) async {
      _register(result);
      await _pump(tester);
      expect(find.byType(PageSlideCard), findsNothing);
      expect(tester.getTopLeft(find.text('İçerik')).dy, 0);
    });
  }

  testWidgets('slayt metni ve butonları; süre dolunca ilerler, durdurulunca ilerlemez, içerik kaymaz', (tester) async {
    final repo = _register(const Success(_two));
    await _pump(tester);
    verify(() => repo.pageSlider('/havuzlar')).called(1);
    expect(find.text('Havuzlarda kayıtlar açık'), findsOneWidget);
    expect(find.text('Yaz dönemi'), findsOneWidget);
    expect(find.text('Havuzları gör'), findsOneWidget);
    expect(find.text('Etkinlikler'), findsOneWidget);
    final top = tester.getTopLeft(find.text('İçerik')).dy;
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(seconds: 1));
    expect(_index(tester), 1);
    expect(tester.getTopLeft(find.text('İçerik')).dy, top);
    await tester.tap(find.bySemanticsLabel('Otomatik geçişi durdur'));
    await tester.pump(const Duration(seconds: 20));
    expect(_index(tester), 1);
  });

  testWidgets('kaydırma ve nokta slaytı değiştirir', (tester) async {
    _register(const Success(_two));
    await _pump(tester, still: true);
    await tester.fling(find.byType(PageSlideCard), const Offset(-200, 0), 800);
    await tester.pump();
    expect(_index(tester), 1);
    await tester.tap(find.bySemanticsLabel('1. slayt: Havuzlarda kayıtlar açık'));
    await tester.pump();
    expect(_index(tester), 0);
  });

  testWidgets('hareketi azaltta ve B görünümünde kendiliğinden ilerlemez; B tek buton çizer', (tester) async {
    _register(const Success(_two));
    await _pump(tester, still: true);
    await tester.pump(const Duration(seconds: 30));
    expect(_index(tester), 0);
    await tester.pumpWidget(const SizedBox());
    _register(Success(PageSlider(slides: _two.slides, campaign: true)));
    await _pump(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(_index(tester), 0);
    expect(find.text('Havuzları gör'), findsOneWidget);
    expect(find.text('Etkinlikler'), findsNothing);
  });

  testWidgets('yol değişince yeni sayfanın slider\'ı sorulur', (tester) async {
    final repo = _register(const Success(_two));
    when(() => repo.pageSlider('/duyurular')).thenAnswer((_) async => const Success(null));
    await _pump(tester);
    await _pump(tester, path: '/duyurular');
    expect(find.byType(PageSlideCard), findsNothing);
  });

  for (final (name, result, shown) in <(String, ApiResult<PageSlider?>, bool)>[
    ('slider var', const Success(_two), true),
    ('204', const Success(null), false),
    ('hata', const Failure(NetworkException()), false),
  ]) {
    testWidgets('$name: ekrana bir kez bildirilir', (tester) async {
      _register(result);
      final reports = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ListView(children: [PageTopSlider(SliderPaths.home, onShown: reports.add)])),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(reports, [shown]);
    });
  }

  testWidgets('dar ekran ve büyük yazıda taşmaz', (tester) async {
    _register(const Success(_two));
    await _pump(tester, scale: 2, width: 320);
    expect(tester.takeException(), isNull);
    expect(find.byType(CarouselDots), findsOneWidget);
  });
}

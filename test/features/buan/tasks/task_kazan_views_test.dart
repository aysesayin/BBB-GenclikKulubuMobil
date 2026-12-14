// İzle Kazan, Çek Kazan ve Fikrin ile Kazan ekranları (sözleşme §6.3, §6.4): canlıda görev yoksa sayfa açık durmaz
// ("Yakında" yok); tema sekmeleri, konu, konum rızası, kapalı sekme notu, Gönderilerim; izlemede onay bekleyen hâl,
// yaş kilidi, sıradaki videoya geçiş.
import 'dart:async';
import 'dart:convert';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/photo_report.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/watch_video.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/photo_report/view/photo_report_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/watch/view/watch_earn_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/watch/widgets/video_stage.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/task_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Watch extends Mock implements WatchEarnRepository {}

/// Sayfanın dikey listesi (metin alanının kendi kaydırıcısı değil).
Finder _list() => find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;

class _Photo extends Mock implements PhotoReportRepository {}

const _video = WatchVideo(
  id: 'v',
  youtubeId: 'y',
  title: 'Gençlik',
  source: 'Bursa Gençlik',
  durationSec: 120,
  reward: 30,
  upNext: [UpcomingVideo(id: 'u', title: 'Spor', reward: 40)],
);

const _types = [
  PhotoReportType(
    id: 'FOTO_GUZEL',
    label: 'Şehrin güzellikleri',
    reward: 50,
    theme: 'GUZELLIK',
    categories: [ReportCategory(id: 'PARK_BAHCE'), ReportCategory(id: 'CEVRE')],
    minTextLength: 10,
    maxTextLength: 500,
  ),
  PhotoReportType(
    id: 'FOTO_SORUN',
    label: 'Sorun bildir',
    reward: 40,
    theme: 'SORUN',
    categories: [ReportCategory(id: 'ULASIM')],
    minTextLength: 10,
    maxTextLength: 500,
    status: BuanTaskStatus.pending,
  ),
  PhotoReportType(
    id: 'FIKIR_1',
    label: 'Fikrin ile kazan',
    reward: 30,
    requiresPhoto: false,
    categories: [ReportCategory(id: 'GENCLIK_MERKEZI'), ReportCategory(id: 'DIGER')],
    minTextLength: 20,
    maxTextLength: 1000,
  ),
];

void main() {
  late _Watch watch;
  late _Photo photo;
  // 1×1 PNG (önizleme gerçekten çözülür).
  final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

  setUpAll(() async {
    await initializeDateFormatting('tr');
    SharedPreferences.setMockInitialValues({});
    sl.registerSingleton<CacheStore>(await CacheStore.create());
    registerFallbackValue(const PhotoReportDraft(typeId: '', categoryId: '', note: ''));
  });

  tearDownAll(sl.reset);

  setUp(() {
    watch = _Watch();
    photo = _Photo();
    if (sl.isRegistered<WatchEarnRepository>()) sl.unregister<WatchEarnRepository>();
    if (sl.isRegistered<PhotoReportRepository>()) sl.unregister<PhotoReportRepository>();
    sl
      ..registerSingleton<WatchEarnRepository>(watch)
      ..registerSingleton<PhotoReportRepository>(photo);
    when(() => watch.current(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Success(_video));
    when(() => watch.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')))
        .thenAnswer((_) async => const Success<WatchSession?>(null));
    when(photo.types).thenAnswer((_) async => const Success(_types));
    when(photo.mine).thenAnswer(
      (_) async => Success([
        PhotoReport(
          id: 'r1',
          title: 'Durak',
          createdAt: DateTime(2026, 12, 9),
          status: ReportStatus.rejected,
          statusNote: 'Fotoğraf net değil',
          documentId: 'b-1',
          topic: 'ULASIM',
        ),
      ]),
    );
    when(() => photo.photoUrl(any())).thenAnswer((_) async => const Failure(NotFoundException(code: 'dosya.erisilemez')));
  });

  /// `/buan` (görev listesi) altında görev ekranları; [push] verilirse liste açılıp ekran üstüne itilir.
  Future<GoRouter> pumpRouter(WidgetTester tester, {required String initial, String? push, Widget? photoView}) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(path: Routes.buan, builder: (_, _) => const Scaffold(body: Text('Görev listesi'))),
        GoRoute(path: Routes.watchEarn, builder: (_, s) => WatchEarnView(taskId: s.uri.queryParameters['gorev'])),
        GoRoute(
          path: Routes.photoReport,
          builder: (_, s) => photoView ?? PhotoReportView(initialTypeId: s.uri.queryParameters['gorev'] ?? s.uri.queryParameters['tur']),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (push != null) {
      unawaited(router.push(push));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    return router;
  }

  group('canlıda görev yok: sayfa açık durmaz', () {
    testWidgets('İzle Kazan listeden itildiyse sessizce geri döner; "Yakında" ve hata yok', (tester) async {
      when(() => watch.current(taskId: any(named: 'taskId'))).thenAnswer((_) async => const Failure(UnavailableException()));
      await pumpRouter(tester, initial: Routes.buan, push: Routes.watchEarn);
      await tester.pumpAndSettle();
      expect(find.text('Görev listesi'), findsOneWidget);
      expect(find.textContaining('Yakında'), findsNothing);
      expect(find.byType(ErrorStateView), findsNothing);
    });

    testWidgets('Çek Kazan derin bağlantıyla açıldıysa BU\'AN\'a gider', (tester) async {
      when(photo.types).thenAnswer((_) async => const Failure(UnavailableException()));
      await pumpRouter(tester, initial: Routes.photoReport);
      await tester.pumpAndSettle();
      expect(find.text('Görev listesi'), findsOneWidget);
      expect(find.textContaining('Yakında'), findsNothing);
    });

    testWidgets('ağ hatası sayfada kalır (Tekrar dene)', (tester) async {
      when(photo.types).thenAnswer((_) async => const Failure(NetworkException()));
      await pumpRouter(tester, initial: Routes.photoReport);
      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(find.text('Görev listesi'), findsNothing);
    });
  });

  group('İzle Kazan', () {
    testWidgets('kaynak, kural; sıradaki video ödülüyle dokunulabilir ve aynı ekranda açılır', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRouter(tester, initial: Routes.buan, push: Routes.watchEarnFor('v'));
      expect(find.text('BURSA GENÇLİK'), findsOneWidget);
      expect(find.text('İzlemeye devam et'), findsOneWidget);
      expect(find.text('SIRADAKİ VİDEOLAR'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Spor, 40 BUAN. İzlemek için dokun.')), findsOneWidget);
      await tester.ensureVisible(find.text('Spor'));
      await tester.tap(find.text('Spor'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      verify(() => watch.current(taskId: 'u')).called(1);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('daha önce onaya düşen video: "onay bekliyor", kutlama ve "+N" bandı yok', (tester) async {
      when(() => watch.current(taskId: any(named: 'taskId'))).thenAnswer(
        (_) async => const Success(
          WatchVideo(id: 'v', youtubeId: 'y', title: 'Gençlik', durationSec: 120, reward: 30, completed: true, pendingApproval: true),
        ),
      );
      await pumpRouter(tester, initial: Routes.watchEarn);
      expect(find.text('Bu videonun ödülü onay bekliyor'), findsOneWidget);
      expect(find.byType(WatchDoneBanner), findsNothing);
      expect(find.byType(WatchPendingBanner), findsNothing, reason: 'şerit yalnız bu oturumdaki tamamlamada');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('yaş kilidi: halkada kilit, yaş mesajı ve "BUAN kazandırmaz" kuralı', (tester) async {
      when(() => watch.current(taskId: any(named: 'taskId'))).thenAnswer(
        (_) async => const Success(
          WatchVideo(id: 'v', youtubeId: 'y', title: 'Gençlik', durationSec: 120, reward: 30, lock: BuanTaskLock.age, minAge: 18),
        ),
      );
      await pumpRouter(tester, initial: Routes.watchEarn);
      expect(find.text('Bu video senin yaş grubuna açık değil'), findsOneWidget);
      expect(find.text('İzleyebilirsin ama BUAN kazandırmaz.'), findsOneWidget);
      expect(tester.widget<WatchProgressCard>(find.byType(WatchProgressCard)).locked, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Çek Kazan / Fikrin ile Kazan', () {
    testWidgets('tema sekmeleri, konu seçimi, konum anahtarı kapalı; ret gerekçesi ve önizleme yer tutucusu', (tester) async {
      await pumpRouter(tester, initial: Routes.photoReport);
      expect(find.text('Güzellik'), findsOneWidget);
      expect(find.text('Sorun'), findsOneWidget);
      expect(find.text('Fikir'), findsOneWidget);
      expect(find.text('Konu seç'), findsOneWidget);
      expect(find.text('Park ve bahçe'), findsOneWidget);
      expect(find.text('Çevre'), findsOneWidget);
      expect(find.text('Konumumu ekle'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await tester.scrollUntilVisible(find.text('En az 10, en çok 500 karakter'), 200, scrollable: _list());
      await tester.scrollUntilVisible(find.text('Gönderilerim'), 200, scrollable: _list());
      expect(find.textContaining('Gerekçe: Fotoğraf net değil'), findsOneWidget);
      expect(find.textContaining('Ulaşım'), findsOneWidget);
      expect(find.text('Reddedildi'), findsOneWidget);
      expect(find.textContaining('Yakında'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('onay bekleyen sekme kapalı: not, gönder düğmesi yok, kamera pasif', (tester) async {
      await pumpRouter(tester, initial: '${Routes.photoReport}?gorev=FOTO_SORUN');
      expect(find.text('Önceki gönderin incelemede. Sonuçlanınca yeni gönderi yapabilirsin.'), findsOneWidget);
      expect(find.text('Gönder'), findsNothing);
      expect(find.text('Konu: Ulaşım'), findsOneWidget, reason: 'tek konu sabit');
      final camera = find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == 'Kamerayla çek');
      expect(tester.widget<AppIconButton>(camera).onPressed, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('fotoğraf seç → konu → not → gönder: taslak konumsuz gider, incelemeye alındı sayfası açılır', (tester) async {
      when(() => photo.submit(any())).thenAnswer(
        (_) async => Success(PhotoReport(id: 'r2', title: 'Şehrin güzellikleri', createdAt: DateTime(2026, 12, 11))),
      );
      final sources = <ImageSource>[];
      await pumpRouter(
        tester,
        initial: Routes.photoReport,
        photoView: PhotoReportView(
          pickImage: (s) async {
            sources.add(s);
            return png;
          },
          locate: () async => (lat: 40.19, lng: 29.06),
        ),
      );
      final submit = find.widgetWithText(AppButton, 'Gönder');
      expect(tester.widget<AppButton>(submit).onPressed, isNull);
      await tester.tap(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == 'Galeriden seç'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(sources, [ImageSource.gallery]);
      expect(find.bySemanticsLabel('Gönderdiğin fotoğraf'), findsOneWidget);
      await tester.scrollUntilVisible(find.byType(TextField), 200, scrollable: _list());
      await tester.tap(find.text('Çevre'));
      await tester.enterText(find.byType(TextField), 'Parktaki çiçekler açtı');
      await tester.pump();
      expect(tester.widget<AppButton>(submit).onPressed, isNotNull);
      await tester.tap(submit);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 600));
      final draft = verify(() => photo.submit(captureAny())).captured.single as PhotoReportDraft;
      expect((draft.typeId, draft.categoryId, draft.note, draft.photoMime, draft.latitude), ('FOTO_GUZEL', 'CEVRE', 'Parktaki çiçekler açtı', 'image/png', null));
      expect(find.text('Gönderin incelemeye alındı'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('metin sayacı "n/max" UTF-16 birimiyle; emojili metin sınırda kesilir, "Gönder" açık kalır', (tester) async {
      await pumpRouter(tester, initial: Routes.photoReport, photoView: PhotoReportView(pickImage: (_) async => png));
      await tester.tap(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == 'Galeriden seç'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(find.byType(TextField), 200, scrollable: _list());
      await tester.tap(find.text('Çevre'));
      await tester.scrollUntilVisible(find.text('0/500'), 100, scrollable: _list());
      expect(find.text('0/500'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Parktaki çiçekler 🌸');
      await tester.pump();
      expect(find.text('20/500'), findsOneWidget, reason: 'emoji 2 birim');

      // Sınırı aşan yapıştırma: 499 harf + emoji (501 birim) → emoji alınmaz, metin 499 birimde kalır.
      await tester.enterText(find.byType(TextField), '${'a' * 499}🌸');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'a' * 499);
      expect(find.text('499/500'), findsOneWidget);
      expect(tester.widget<AppButton>(find.widgetWithText(AppButton, 'Gönder')).onPressed, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('konum anahtarı: izin yoksa kapanır ve "konumsuz gönderilir" yazar', (tester) async {
      await pumpRouter(tester, initial: Routes.photoReport, photoView: PhotoReportView(locate: () async => null));
      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(find.text('Konum izni verilmedi. Fotoğraf konumsuz gönderilir.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('?tur=idea → Fikir sekmesi: fotoğraf ve konum yok, 20–1000 sınırı', (tester) async {
      await pumpRouter(tester, initial: '${Routes.photoReport}?tur=idea');
      expect(find.text('Fikrin ile Kazan'), findsOneWidget);
      expect(find.text('Konumumu ekle'), findsNothing);
      await tester.scrollUntilVisible(find.text('En az 20, en çok 1000 karakter'), 200, scrollable: _list());
      expect(find.text('Gençlik merkezi'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('gönderim hatası kodla yerelleşir (belge kullanılmış)', (tester) async {
      when(() => photo.submit(any())).thenAnswer((_) async => const Failure(ValidationException(code: 'buan.belge_kullanilmis')));
      await pumpRouter(tester, initial: Routes.photoReport, photoView: PhotoReportView(pickImage: (_) async => png));
      await tester.tap(find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == 'Kamerayla çek'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(find.byType(TextField), 200, scrollable: _list());
      await tester.tap(find.text('Çevre'));
      await tester.enterText(find.byType(TextField), 'Parktaki çiçekler açtı');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Gönder'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Bu fotoğrafı daha önce gönderdin.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('görev kartı ekran okuyucuda ödülü de okur (tek tutar ya da aralık); izleme görevi "Otomatik" değil', (tester) async {
    final semantics = tester.ensureSemantics();
    Future<void> card(BuanTask t) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangeNotifierProvider(
          create: (_) => UiPrefsController(sl<CacheStore>()),
          child: Scaffold(body: TaskCard(task: t, onTap: () {})),
        ),
      ),
    );
    await card(const BuanTask(id: 'v', type: BuanTaskType.watch, title: 'Haftanın videosu', subtitle: 'Bursa Gençlik', points: 30));
    expect(find.bySemanticsLabel('Haftanın videosu. Bursa Gençlik. Ödül: 30 BUAN. Durum: Yapılabilir'), findsOneWidget);
    await card(const BuanTask(id: 's', type: BuanTaskType.spin, title: 'Günlük Şans', subtitle: 'Çevir', points: 10, pointsMax: 200));
    expect(find.bySemanticsLabel(RegExp('Ödül: 10 ile 200 arası BUAN')), findsOneWidget);
    semantics.dispose();
  });
}

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_management.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/link/view/child_device_link_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view/child_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../child_profile/link/child_link_fakes.dart';
import 'child_management_fakes.dart';

void main() {
  late FakeChildManagementRepository repo;
  late FakeChildLinkRepository linkRepo;
  String? popped;
  String? linkResult;

  setUp(() {
    repo = FakeChildManagementRepository();
    linkRepo = FakeChildLinkRepository();
    popped = null;
    linkResult = null;
  });

  /// Liste ('/') detayı push eder; dönüş değeri [popped]'a yazılır. Bağlama ekranı [linkResult] ile kapanır.
  Future<void> pump(WidgetTester tester, {bool settle = true}) async {
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final cache = await CacheStore.create();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Builder(
              builder: (c) => TextButton(onPressed: () async => popped = await c.push<String>('/d'), child: const Text('liste')),
            ),
          ),
        ),
        GoRoute(
          path: '/d',
          builder: (_, _) => ChildDetailView(
            childId: 'c-1',
            args: const ChildDetailArgs(name: 'Deniz S. E.'),
            repository: repo,
            linkRepository: linkRepo,
            now: () => testNow,
          ),
        ),
        GoRoute(
          path: Routes.childDeviceLinkPattern,
          builder: (c, s) => Scaffold(
            body: TextButton(
              onPressed: () => c.pop(linkResult),
              child: Text('bağla ${s.pathParameters['id']} ${s.uri.queryParameters['mod'] ?? ''}'),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>(
        create: (_) => UiPrefsController(cache),
        child: MaterialApp.router(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await tester.tap(find.text('liste'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }
  }

  Finder switchOf(ChildPermission p) =>
      find.descendant(of: find.byKey(Key('childPermission-${p.wire}')), matching: find.byType(Switch));

  testWidgets('sitedeki sıra: başlık, özet, çıkış istekleri, izinler, cihazlar + eylemler', (tester) async {
    await pump(tester);
    expect(find.text('Deniz · çocuk profili'), findsOneWidget);
    // Özet.
    expect(find.text('1.240'), findsOneWidget);
    expect(find.text('Kaşif'), findsOneWidget);
    expect(find.text('Son giriş'), findsOneWidget);
    expect(find.text('Açık başvuru'), findsOneWidget);
    expect(find.text('Son aldığı fırsatlar'), findsOneWidget);
    // Çıkış istekleri: "{ad} · {cihaz}", son geçerlilik, kod.
    expect(find.text('Profilden çıkış istekleri'), findsOneWidget);
    expect(find.text('Deniz · Redmi Note 13'), findsOneWidget);
    expect(find.textContaining('Son geçerlilik:'), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);
    // İzinler: açıklama, kurumun kapattığı kilitli (anahtar yok), "Ödeme ve kayıt · Veli yapar".
    expect(find.text('Oyunlar ve bilgi yarışması'), findsOneWidget);
    expect(find.text('Kurum bu bölümü kapattı'), findsOneWidget);
    expect(switchOf(ChildPermission.gift), findsNothing);
    expect(switchOf(ChildPermission.game), findsOneWidget);
    expect(find.text('Veli yapar'), findsOneWidget);
    expect(find.byKey(const Key('childPermissionsChangedAt')), findsOneWidget);
    // Cihazlar: başlık n/sınır, yol · son kullanım, 7 gün işareti.
    expect(find.text('Bağlı cihazlar (2/3)'), findsOneWidget);
    expect(find.text('Uzun süredir kullanılmıyor'), findsOneWidget);
    expect(find.textContaining('son kullanım'), findsNWidgets(2));
    // Eylemler: Cihaz bağla, PIN belirle, Bu cihazı çocuğa ata; PIN notu.
    expect(find.byKey(const Key('childLink-c-1')), findsOneWidget);
    expect(find.text('PIN belirle'), findsOneWidget);
    expect(find.byKey(const Key('childAssign-c-1')), findsOneWidget);
    expect(find.text('PIN belirlemezsen çocuğun cihazındaki çıkış yalnız senin onayınla yapılır.'), findsOneWidget);
    // Sıra.
    final y = [
      find.byKey(const Key('childSummary')),
      find.byKey(const Key('childSignOutRequests')),
      find.text('İzinler'),
      find.byKey(const Key('childDevices')),
    ].map((f) => tester.getTopLeft(f).dy).toList();
    expect(y, [...y]..sort());
  });

  testWidgets('eksik alanlar çizilmez (karar 0048); son giriş yoksa "Henüz yok"', (tester) async {
    repo.summaries.add(const Success(ChildSummary(id: 'c-1', devices: [])));
    repo.requestsNow = [];
    await pump(tester);
    expect(find.text('Henüz yok'), findsOneWidget);
    expect(find.text("BU'AN"), findsNothing);
    expect(find.text('Açık başvuru'), findsNothing);
    expect(find.text('Son aldığı fırsatlar'), findsNothing);
    expect(find.text('Profilden çıkış istekleri'), findsNothing);
    expect(find.text('Bağlı cihaz yok.'), findsOneWidget);
    expect(find.text('Deniz S. E. · çocuk profili'), findsOneWidget, reason: 'başlık listedeki adla');
  });

  testWidgets('bağlama kapalı: not, "Cihaz bağla"/"ata" yok, PIN var', (tester) async {
    linkRepo.texts.add(const Failure(NotFoundException(code: ChildProfileCodes.disclosureMissing)));
    await pump(tester);
    expect(find.byKey(const Key('childLinkUnavailable')), findsOneWidget);
    expect(find.byKey(const Key('childLink-c-1')), findsNothing);
    expect(find.byKey(const Key('childAssign-c-1')), findsNothing);
    expect(find.text('PIN belirle'), findsOneWidget);
  });

  testWidgets('sınır dolu: not, bağlama düğmeleri pasif', (tester) async {
    repo.devicesNow = [freshDevice, staleDevice, ChildLinkedDevice(sessionId: 'o-3', deviceName: 'Tablet', lastUsed: testNow)];
    await pump(tester);
    expect(find.text('En çok 3 cihaz bağlanabilir. Yeni cihaz için önce birini kaldır.'), findsOneWidget);
    final link = tester.widget<AppButton>(find.byKey(const Key('childLink-c-1')));
    expect(link.onPressed, isNull);
  });

  testWidgets('istekler 10 sn\'de bir yoklanır; onaylanınca düşer ve özet tazelenir', (tester) async {
    await pump(tester);
    final calls = repo.requestCalls;
    await tester.pump(const Duration(seconds: 10));
    expect(repo.requestCalls, calls + 1);
    final summaries = repo.summaryCalls;
    await tester.tap(find.byKey(const Key('childRequestApprove-i-1')));
    await tester.pumpAndSettle();
    expect(repo.approveCalls, ['i-1']);
    expect(find.text('Deniz için çıkış onaylandı.'), findsOneWidget);
    expect(find.text('482 913'), findsNothing);
    expect(repo.summaryCalls, summaries + 1);
  });

  testWidgets('cihaz kaldır: onaydan sonra istek ve "{cihaz} kaldırıldı."; vazgeçince istek yok', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('childDeviceRemove-o-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(repo.removeCalls, isEmpty);

    await tester.tap(find.byKey(const Key('childDeviceRemove-o-2')));
    await tester.pumpAndSettle();
    expect(find.text('Bu cihazdaki profil hemen kapanır.'), findsOneWidget);
    await tester.tap(find.text('Kaldır').last);
    await tester.pumpAndSettle();
    expect(repo.removeCalls, ['o-2']);
    expect(find.text('iPad kaldırıldı.'), findsOneWidget);
    expect(find.byKey(const Key('childDeviceRemove-o-2')), findsNothing);
  });

  testWidgets('izin anahtarı: değişen izin gider; hata gelince geri döner ve kartta yazar', (tester) async {
    await pump(tester);
    await tester.tap(switchOf(ChildPermission.game));
    await tester.pumpAndSettle();
    expect(repo.updateCalls.single, {ChildPermission.game: false});
    expect(tester.widget<Switch>(switchOf(ChildPermission.game)).value, isFalse);

    repo.updates.add(const Failure(ValidationException(code: ChildProfileCodes.permissionInvalid)));
    await tester.tap(switchOf(ChildPermission.buan));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(switchOf(ChildPermission.buan)).value, isTrue, reason: 'geri alındı');
    expect(find.text('Bilinmeyen izin.'), findsOneWidget);
  });

  testWidgets('PIN: iki kez, gizli; ön denetim; sunucu hatası; kaydedince "PIN değiştir"', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('childPin')));
    await tester.pumpAndSettle();
    expect(find.text('Deniz için PIN belirle'), findsOneWidget);
    final field = find.descendant(of: find.byKey(const Key('childPinNew')), matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).obscureText, isTrue);

    Future<void> save(String a, String b) async {
      await tester.enterText(find.byKey(const Key('childPinNew')), a);
      await tester.enterText(find.byKey(const Key('childPinConfirm')), b);
      await tester.tap(find.byKey(const Key('childPinSave')));
      await tester.pumpAndSettle();
    }

    await save('1234', '1234');
    expect(find.text('PIN ardışık rakamlardan oluşamaz.'), findsOneWidget);
    await save('2580', '2581');
    expect(find.text('İki PIN aynı değil.'), findsOneWidget);
    expect(repo.pinCalls, isEmpty);

    repo.pins.add(const Failure(ServerException()));
    await save('2580', '2580');
    expect(find.text('PIN kaydedilemedi. Biraz sonra tekrar dene.'), findsOneWidget);

    await save('2580', '2580');
    expect(repo.pinCalls, ['2580', '2580']);
    expect(find.text('PIN kaydedildi.'), findsOneWidget);
    expect(find.text('PIN değiştir'), findsOneWidget);
  });

  testWidgets('"Cihaz bağla" bağlama ekranını açar; "Cihaz kaldır" dönüşünde özet tazelenir', (tester) async {
    await pump(tester);
    linkResult = ChildDeviceLinkResult.manageDevices;
    await tester.tap(find.byKey(const Key('childLink-c-1')));
    await tester.pumpAndSettle();
    expect(find.text('bağla c-1 '), findsOneWidget);
    final calls = repo.summaryCalls;
    await tester.tap(find.text('bağla c-1 '));
    await tester.pumpAndSettle();
    expect(repo.summaryCalls, calls + 1);
    expect(find.byKey(const Key('childDevices')), findsOneWidget);
  });

  testWidgets('404 bulunamadi: listeye "stale" ile döner', (tester) async {
    repo.summaries.add(const Failure(notFoundError));
    await pump(tester);
    expect(popped, ChildDetailResult.stale);
    expect(find.text('liste'), findsOneWidget);
    expect(find.text('Çocuk bulunamadı.'), findsOneWidget);
  });

  testWidgets('merkez_hesabi_gerekli: "Önce listeyi yenile" → listeye "sync" ile döner', (tester) async {
    repo.summaries.add(const Failure(ValidationException(code: ChildProfileCodes.centralAccountRequired)));
    await pump(tester, settle: false);
    expect(find.text('Önce listeyi yenile'), findsOneWidget);
    await tester.tap(find.text('Çocuk İşlemleri'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(popped, ChildDetailResult.syncChildren);
  });
}

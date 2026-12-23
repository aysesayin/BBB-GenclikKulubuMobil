import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view/applications_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view/application_form_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/view_model/application_form_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/widgets/condition_parts.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view/payment_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/pool/view/pools_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session/view/session_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/sports_school/view/sports_school_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/tennis/view/tennis_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/service_row_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../events/discover_test_app.dart';
import '../training/training_fakes.dart';
import 'payment/payment_fakes.dart';
import 'svc_fixtures.dart';

class _MockEventRepository extends Mock implements EventRepository {}

Object? _data(String name) => (jsonDecode(File('assets/mock/$name').readAsStringSync()) as Map)['data'];

/// Ekranlar gerçek mock verisiyle 393 ve 360 px genişlikte taşmadan çizilir.
void main() {
  late MockFacilityRepository facility;
  late MockApplicationRepository apps;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(DateTime(2026));
  });

  /// Demo şartları kişiye göre (mock varlığı); olmayan kişi 404 → sabit kutular.
  void stubDemoConditions() => when(
    () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
  ).thenAnswer((i) async {
    final file = File('assets/mock/services.items.itm-mihrapli-kurs.conditions.${i.namedArguments[#participantId]}.json');
    if (!file.existsSync()) return const Failure(NotFoundException());
    return Success(ProgramConditions.fromJson(Json.map((jsonDecode(file.readAsStringSync()) as Map)['data'])));
  });

  setUp(() {
    facility = MockFacilityRepository();
    apps = MockApplicationRepository();
    when(() => facility.pools()).thenAnswer((_) async => Success(PoolCatalog.fromJson(Json.map(_data('services.pools.json')))));
    when(
      () => facility.items(any()),
    ).thenAnswer((_) async => Success(Json.list(_data('services.facilities.fac-fethiye.items.json'), ServiceItem.fromJson)));
    when(
      () => facility.sessions(
        any(),
        from: any(named: 'from'),
        to: any(named: 'to'),
      ),
    ).thenAnswer((_) async => Success(SessionWeek.fromJson(Json.map(_data('services.items.itm-fethiye-gunluk.sessions.json')))));
    when(
      () => facility.sportsCatalog(),
    ).thenAnswer((_) async => Success(SportsCatalog.fromJson(Json.map(_data('services.sports-branches.json')))));
    when(
      () => facility.tennisProducts(),
    ).thenAnswer((_) async => Success(Json.list(_data('services.tennis-products.json'), TennisProduct.fromJson)));
    when(
      () => apps.list(status: any(named: 'status')),
    ).thenAnswer((_) async => Success(Json.list(_data('applications.json'), Application.fromJson)));
    when(() => apps.offers()).thenAnswer((_) async => const Success([]));
    when(() => apps.refundRequests()).thenAnswer((_) async => const Success([]));
    sl
      ..registerSingleton<FacilityRepository>(facility)
      ..registerSingleton<TrainingRepository>(FakeTrainingRepository())
      ..registerSingleton<CartRepository>(MockCartRepository())
      ..registerSingleton<ApplicationRepository>(apps)
      ..registerSingleton<PaymentLauncher>(MockPaymentLauncher());
  });

  tearDown(sl.reset);

  Future<void> pump(WidgetTester tester, Widget child, double width, {bool easy = false}) async {
    tester.view.physicalSize = Size(width * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final prefs = await testUiPrefs(easyMode: easy);
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  for (final width in [393.0, 360.0]) {
    testWidgets('Havuzlar @$width', (tester) async {
      await pump(tester, const PoolsView(), width);
      expect(find.text('4 hizmette kayıt açık'), findsNWidgets(3)); // Fethiye, Gürsu, Kestel kartları
      expect(find.text('Kayıt açık'), findsOneWidget);
      expect(find.text('Yüzme Bilen Üye'), findsOneWidget); // 6. Dönem'inki ayrı dönemde
      expect(find.text('102 yer'), findsOneWidget);
      expect(find.textContaining('6. Dönem kaydı'), findsOneWidget);
      expect(find.text('Antrenör seçer · 1 program'), findsOneWidget);
      expect(find.text('Alt Yapı Takımı'), findsNothing); // katlı
      expect(tester.takeException(), isNull);
    });

    testWidgets('Seans @$width', (tester) async {
      await pump(tester, const SessionView(itemId: 'itm-fethiye-gunluk'), width);
      expect(find.text('Fethiye Havuzu'), findsOneWidget);
      expect(find.text('Bir seans seç'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Başvuru bilgileri @$width: sepet uyarısı, grup, form, onay, katılım şartları; doldurunca düğme açılır', (tester) async {
      final cart = MockCartRepository();
      when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
      when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(items: [kCartItem]), deadline: null)));
      when(
        () => cart.precheck(
          programId: any(named: 'programId'),
          participantId: any(named: 'participantId'),
          groupId: any(named: 'groupId'),
          sessionId: any(named: 'sessionId'),
        ),
      ).thenAnswer((_) async => const Success(Precheck(warnings: [PrecheckItem(code: 'kayit.yakin_saat', message: 'Yakın saatte başka kaydın var.')])));
      when(() => facility.programApplication(any())).thenAnswer(
        (_) async => Success(ProgramApplication.fromJson(Json.map(_data('services.items.itm-mihrapli-kurs.application.json')))),
      );
      stubDemoConditions();
      final args = ApplicationFormArgs(programId: 'itm-mihrapli-kurs', participantId: 'chd-deniz', slotStart: DateTime(2026, 10, 13, 17));
      late ApplicationFormViewModel vm;
      await pump(
        tester,
        ApplicationFormView(args: args, createViewModel: () => vm = ApplicationFormViewModel(
          facility,
          cart,
          _MockEventRepository(),
          applications: MockApplicationRepository(),
          payment: MockPaymentLauncher(),
          args: args,
        )),
        width,
      );
      expect(find.text('Başvuru bilgileri'), findsOneWidget);
      expect(find.textContaining('bırakılacak'), findsOneWidget);
      // Grup kartı günleri yazar (sunucunun grup adı değil); seçili grubun ders tarihleri açılır.
      await tester.scrollUntilVisible(find.text('Salı ve Perşembe'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Salı ve Perşembe'), findsOneWidget);
      expect(find.text('Bu seansın 8 dersi'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Veli telefonu *'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Veli telefonu *'), findsOneWidget);
      // Mock program `kayitEylemi: BASVUR` (ortak karar 0071): site gibi "Başvuruyu gönder".
      AppButton submit() => tester.widget<AppButton>(find.widgetWithText(AppButton, 'Başvuruyu gönder'));
      expect(submit().onPressed, isNull);
      expect(find.textContaining('Önce bunları tamamla:'), findsOneWidget);

      vm
        ..setAnswer('VELI_TELEFONU', '05550000000')
        ..setAnswer('soru:q-alerji', 'HAYIR')
        ..setConsent('mad-kvkk', value: true);
      await tester.pump();
      expect(find.text('Önce bunları tamamla: Veli izni, Sağlık beyanı'), findsOneWidget);
      final list = find.byType(Scrollable).first;
      Finder inCard(String id, Finder f) => find.descendant(of: find.byKey(ValueKey('cond-$id')), matching: f);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('cond-krt-yas')), 200, scrollable: list);
      expect(find.text('Katılım şartları'), findsOneWidget);
      expect(inCard('krt-yas', find.text('Sağlanıyor')), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('eşlik edeceğimi'), 200, scrollable: list);
      expect(inCard('krt-veli', find.text('Onay gerekli')), findsOneWidget);
      expect(inCard('krt-veli', find.text('Veli izin belgesi yükle ya da çocuğuna eşlik edeceğini beyan et.')), findsOneWidget);
      expect(inCard('krt-veli', find.text('Belge yükle')), findsOneWidget);
      // Satır alt çubuğun altında kalmasın.
      await tester.ensureVisible(find.textContaining('eşlik edeceğimi'));
      await tester.pump();
      await tester.tap(find.textContaining('eşlik edeceğimi'));
      await tester.pump();
      expect(inCard('krt-veli', find.text('Onaylandı')), findsOneWidget);
      expect(find.text('Önce bunları tamamla: Sağlık beyanı'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('cond-krt-saglik')), 200, scrollable: list);
      expect(inCard('krt-saglik', find.text('Onay gerekli')), findsOneWidget);
      expect(inCard('krt-saglik', find.text('Devam etmek için aşağıdaki kutuyu işaretle.')), findsOneWidget);
      vm.setDeclaration('SAGLIK_BEYANI', value: true);
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Veli de kayıt olur'), 200, scrollable: list);
      expect(find.text('Veli kaydı ücretsiz'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Yakın saatte başka kaydın var.'), 200, scrollable: list);
      expect(find.text('Yakın saatte başka kaydın var.'), findsOneWidget);
      expect(find.textContaining('Önce bunları tamamla:'), findsNothing);
      expect(submit().onPressed, isNotNull);
      expect(vm.submission.declarations, {'REFAKATCI', 'SAGLIK_BEYANI'});
      expect(tester.takeException(), isNull);
    });

    testWidgets('Başvuru bilgileri @$width: kapalı düğme ve "Göster" eksikleri kırmızıyla işaretler, ilk eksiğe kaydırır', (tester) async {
      final cart = MockCartRepository();
      when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
      when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
      when(
        () => cart.precheck(
          programId: any(named: 'programId'),
          participantId: any(named: 'participantId'),
          groupId: any(named: 'groupId'),
          sessionId: any(named: 'sessionId'),
        ),
      ).thenAnswer((_) async => const Success(Precheck()));
      when(() => facility.programApplication(any())).thenAnswer(
        (_) async => Success(ProgramApplication.fromJson(Json.map(_data('services.items.itm-mihrapli-kurs.application.json')))),
      );
      stubDemoConditions();
      final args = ApplicationFormArgs(programId: 'itm-mihrapli-kurs', participantId: 'chd-deniz', slotStart: DateTime(2026, 10, 13, 17));
      late ApplicationFormViewModel vm;
      await pump(
        tester,
        ApplicationFormView(args: args, createViewModel: () => vm = ApplicationFormViewModel(
          facility,
          cart,
          _MockEventRepository(),
          applications: MockApplicationRepository(),
          payment: MockPaymentLauncher(),
          args: args,
        )),
        width,
      );
      Finder inCard(String id, Finder f) => find.descendant(of: find.byKey(ValueKey('cond-$id')), matching: f);
      // Üstü ekranda ve alt çubuğun üstünde.
      bool onScreen(Finder f) {
        final top = tester.getTopLeft(f).dy;
        return top >= 0 && top < tester.getTopLeft(find.byType(StickyBottomBar)).dy;
      }

      // Kaydırma çizimden sonra başlar; animasyonun ilk karesi süreyi sıfırdan sayar.
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 400));
      }

      // Dokunmadan önce hiçbir şey kırmızı değil.
      expect(find.text('Bu alanı doldurman gerekiyor.'), findsNothing);
      expect(find.text('Göster'), findsOneWidget);

      // Kapalı düğme: ilk eksik (veli telefonu) ekrana gelir; boş zorunlu sorular ve KVKK onayı kırmızı.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pump();
      expect(onScreen(find.text('Veli telefonu *')), isFalse);
      await tester.tap(find.widgetWithText(AppButton, 'Başvuruyu gönder'));
      await settle();
      expect(vm.showMissing, isTrue);
      expect(onScreen(find.text('Veli telefonu *')), isTrue);
      expect(find.text('Bu alanı doldurman gerekiyor.'), findsNWidgets(2));
      expect(find.text('Bu kutuyu işaretlemen gerekiyor.'), findsOneWidget);

      // Doldurulan alanın kırmızısı kalkar; "Göster" sıradaki eksiğe, katılım şartına götürür.
      vm
        ..setAnswer('VELI_TELEFONU', '05550000000')
        ..setAnswer('soru:q-alerji', 'HAYIR')
        ..setConsent('mad-kvkk', value: true);
      await tester.pump();
      expect(find.text('Bu alanı doldurman gerekiyor.'), findsNothing);
      expect(find.text('Bu kutuyu işaretlemen gerekiyor.'), findsNothing);
      await tester.tap(find.text('Göster'));
      await settle();
      expect(onScreen(find.byKey(const ValueKey('cond-krt-veli'))), isTrue);
      final card = tester.widget<AnimatedContainer>(inCard('krt-veli', find.byType(AnimatedContainer)).first);
      final palette = tester.element(find.byKey(const ValueKey('cond-krt-veli'))).palette;
      expect((card.decoration! as BoxDecoration).color, palette.errorSoft, reason: 'beyan bekleyen şart kırmızı');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Başvuru bilgileri @$width: uygunluk engeli nedenleri ve belge yükleme', (tester) async {
      final cart = MockCartRepository();
      when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
      when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
      when(
        () => cart.precheck(
          programId: any(named: 'programId'),
          participantId: any(named: 'participantId'),
          groupId: any(named: 'groupId'),
          sessionId: any(named: 'sessionId'),
        ),
      ).thenAnswer(
        (_) async => const Success(
          Precheck(
            block: PrecheckItem(code: 'sepet.uygunsuz', message: 'Katılım şartları sağlanmıyor.'),
            reasons: [
              PrecheckItem(
                code: 'uygunluk.belge_eksik',
                message: 'Veli izin belgesi yüklenmeli ve onaylanmalı.',
                action: 'belge-yukle:VELI_IZIN_BELGESI',
              ),
              PrecheckItem(code: 'uygunluk.yeterlilik', message: '25 m yüzme için eğitmen onayı gerekir.'),
            ],
          ),
        ),
      );
      when(() => facility.programApplication(any())).thenAnswer(
        (_) async => Success(ProgramApplication.fromJson(Json.map(_data('services.items.itm-mihrapli-kurs.application.json')))),
      );
      stubDemoConditions();
      const args = ApplicationFormArgs(programId: 'itm-mihrapli-kurs', participantId: 'chd-deniz');
      await pump(
        tester,
        ApplicationFormView(
          args: args,
          createViewModel: () => ApplicationFormViewModel(
            facility,
            cart,
            _MockEventRepository(),
            applications: MockApplicationRepository(),
            payment: MockPaymentLauncher(),
            args: args,
          ),
        ),
        width,
      );
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Veli izin belgesi yüklenmeli ve onaylanmalı.'), 200, scrollable: list);
      expect(find.text('Katılım şartları sağlanmıyor.'), findsOneWidget);
      expect(find.textContaining('beyanla karşılanmaz'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(PrecheckReasons), matching: find.text('Belge yükle')),
        findsOneWidget,
        reason: 'eksik belge nedeninde; yeterlilikte yok',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Başvuru bilgileri @$width: kendi adına başvuramazsın (yaş ve yalnız kadın seansı), çocuğunu ekle', (tester) async {
      final cart = MockCartRepository();
      when(() => cart.requiredDocuments(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success([]));
      when(() => cart.cart()).thenAnswer((_) async => const Success(CartSnapshot(cart: Cart(), deadline: null)));
      when(
        () => cart.precheck(
          programId: any(named: 'programId'),
          participantId: any(named: 'participantId'),
          groupId: any(named: 'groupId'),
          sessionId: any(named: 'sessionId'),
        ),
      ).thenAnswer((_) async => const Success(Precheck()));
      when(
        () => facility.programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
      ).thenAnswer((_) async => const Failure(NotFoundException()));
      const man = Participant(id: 'usr-ali', name: 'Ali Yılmaz', age: 30, gender: Gender.male);
      const women = ApplicationGroup(id: 'g-k', name: 'Salı–Perşembe · Kadın', days: [2, 4], start: '20:00', end: '21:00', left: 12, gender: Gender.female);
      Future<ApplicationFormViewModel> open(ProgramApplication program) async {
        when(() => facility.programApplication(any())).thenAnswer((_) async => Success(program));
        const args = ApplicationFormArgs(programId: 'prg-1');
        late ApplicationFormViewModel vm;
        await pump(
          tester,
          // Yeni anahtar: ikinci açılışta ekran baştan kurulur (aynı yerde aynı tür, durum korunmasın).
          ApplicationFormView(key: UniqueKey(), args: args, createViewModel: () => vm = ApplicationFormViewModel(
            facility,
            cart,
            _MockEventRepository(),
            applications: MockApplicationRepository(),
            payment: MockPaymentLauncher(),
            args: args,
          )),
          width,
        );
        return vm;
      }

      // Yalnız kadın seansı, çocuk yok: uyarı, neden ve "Çocuğunu ekle".
      await open(const ProgramApplication(programId: 'prg-1', title: 'Yüzme Bilen Üye – 5. Dönem', groups: [women], participants: [man]));
      expect(find.text('Kimin için'), findsOneWidget);
      expect(find.text('Kendi adına başvuramazsın'), findsOneWidget);
      expect(find.text('Bu programın seansları yalnız kadınlar için.'), findsOneWidget);
      expect(find.text('Çocuğunu ekle'), findsOneWidget);
      expect(find.text('Hesabında ekli çocuk yok'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Yaşı uymuyor, uyan çocuğu var: çocuk seçili gelir; kendisi seçilince uyarı ve kartlarda rozet.
      final vm = await open(const ProgramApplication(programId: 'prg-1', title: 'Basketbol', minAge: 7, maxAge: 15, participants: [man, kChild]));
      expect(vm.participant?.id, 'chd-deniz');
      expect(find.text('Kendi adına başvuramazsın'), findsNothing);
      expect(find.text('Katılamaz · yaş sınırı 7–15'), findsOneWidget);
      expect(find.text('Uygun'), findsOneWidget);
      vm.selectParticipant('usr-ali');
      await tester.pump();
      expect(find.text('Kendi adına başvuramazsın'), findsOneWidget);
      expect(find.text('Bu program 7–15 yaş için.'), findsOneWidget);
      expect(find.text('Uyan çocuğunu yukarıdan seçip onun adına başvurabilirsin.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Spor @$width: Tenis sekmesi yok, Tenis ayrı sayfa', (tester) async {
      await pump(tester, const SportsSchoolView(), width);
      expect(find.text('Yüzme'), findsOneWidget);
      expect(find.byType(SegmentedTabs), findsNothing);
      expect(find.text('Özel ders'), findsNothing);
      await pump(tester, const TennisView(), width);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SegmentedTabs), findsNothing);
      expect(find.text('Özel ders'), findsOneWidget);
      expect(find.text('Yüzme'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Kart ödeme @$width: uzun ad, büyük tutar, alt çubuk taşmaz', (tester) async {
      const request = PaymentRequest(
        registrationId: 'k1',
        amount: 12500.5,
        title: 'Yetişkin Yüzme Kursu · Fethiye Havuzu (Pazartesi–Çarşamba akşam grubu)',
      );
      await pump(
        tester,
        PaymentView(request: request, createViewModel: () => PaymentViewModel(FakePaymentRepository(), request: request)),
        width,
      );
      expect(find.text('Kart bilgileri'), findsOneWidget);
      expect(find.text('12.500,50 ₺ öde'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Seans Kolay Mod @$width: tek gün + büyük gün düğmeleri', (tester) async {
      await pump(tester, const SessionView(itemId: 'itm-fethiye-gunluk'), width, easy: true);
      expect(find.text('Fethiye Havuzu'), findsOneWidget);
      expect(find.bySemanticsLabel('Sonraki gün'), findsOneWidget);
      expect(find.bySemanticsLabel('Önceki gün'), findsOneWidget);
      expect(find.text('Haftalık seans takvimi'), findsNothing);
      expect(find.bySemanticsLabel('Sonraki hafta'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Sonraki gün'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Havuzlar / Spor Kolay Mod @$width: 64 px satırlar', (tester) async {
      await pump(tester, const PoolsView(), width, easy: true);
      expect(find.text('Yüzme Bilen Üye'), findsOneWidget);
      final tile = tester.getSize(find.byType(IconTile).first);
      expect(tile.width, 64);
      await pump(tester, const SportsSchoolView(), width, easy: true);
      expect(find.text('Yüzme'), findsOneWidget);
      expect(find.byType(ServiceRowCard), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Başvurularım @$width: site gibi dört sekme', (tester) async {
      await pump(tester, const ApplicationsView(), width);
      for (final tab in ['Devam eden · 3', 'Yedekte · 0', 'Geçmiş · 1', 'İptal ve iadeler · 1']) {
        expect(find.text(tab), findsOneWidget);
      }
      expect(find.text('Turnikede okut'), findsOneWidget);
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
      await tester.scrollUntilVisible(find.text('Veli eşliğinde'), 200, scrollable: list);
      expect(find.text('Veli eşliğinde'), findsOneWidget);

      final cancelled = find.text('İptal ve iadeler · 1');
      await tester.ensureVisible(cancelled);
      await tester.tap(cancelled);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Gürsu Havuzu · Karma'), findsOneWidget);
      expect(find.text('Turnikede okut'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}

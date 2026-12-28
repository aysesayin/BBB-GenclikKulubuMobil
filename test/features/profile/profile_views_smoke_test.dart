import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/child_access_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_color_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/app/app_config.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/interest_option.dart';
import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/coupon.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/favorite.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/profile_stats.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_document.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/training_approval.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/app_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_management_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/coupon_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/favorite_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/firm_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/interests_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/support_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/survey_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/firm_service.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view/children_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/coupons/view/coupons_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/discounts/view/discounts_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/documents/view/documents_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/favorites/view/favorites_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/interests/view/my_interests_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/view/settings_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/widgets/settings_rows.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/support/view/support_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/support/view/ticket_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/view/profile_view.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view/dues_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../training/training_fakes.dart';
import 'children/child_management_fakes.dart';
import 'helpers.dart';
import 'todo_fakes.dart';

class _MockAppRepository extends Mock implements AppRepository {}

class _MockInterestsRepository extends Mock implements InterestsRepository {}

/// Profilin açılışta okuduğu veliye ait uçlar: kaç kez istendi (çocukta hiç istenmemeli; sunucu 403 döner).
class _CountingFirmService extends FirmService {
  @override
  Future<ApiResult<List<FirmSummary>>> memberships() {
    membershipsCalls++;
    return super.memberships();
  }

  int membershipsCalls = 0;
}

class _CountingTraining extends FakeTrainingRepository {
  int duesCalls = 0;
  @override
  Future<ApiResult<List<AthleteDues>>> dues() {
    duesCalls++;
    return super.dues();
  }
}

class _CountingSurveys extends FakeSurveyRepository {
  int pendingCalls = 0;
  @override
  Future<ApiResult<List<SurveySummary>>> pending() {
    pendingCalls++;
    return super.pending();
  }
}

class _MockFavoriteRepository extends Mock implements FavoriteRepository {}

class _FakeSession extends SessionController {
  _FakeSession(CacheStore cache, {required this.guest}) : super(secure: SecureStorage(), cache: cache);
  final bool guest;
  @override
  bool get isGuest => guest;
  @override
  bool get isAuthenticated => !guest;
}

void main() {
  late CacheStore cache;
  late _CountingTraining training;
  late _CountingSurveys surveys;
  late _CountingFirmService firm;

  setUpAll(() async {
    registerProfileFallbacks();
    await initializeDateFormatting('tr');
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    final profile = MockProfileRepository();
    final coupons = MockCouponRepository();
    final support = MockSupportRepository();
    final app = _MockAppRepository();
    final interests = _MockInterestsRepository();
    registerFallbackValue(<String>{});
    when(interests.options).thenAnswer(
      (_) async => const Success([
        InterestOption(id: 'int-spor', label: 'Spor', icon: 'ball', tile: 3),
        InterestOption(id: 'int-muzik', label: 'Müzik', icon: 'music'),
        InterestOption(id: 'int-gezi', label: 'Gezi', icon: 'travel', tile: 3),
      ]),
    );
    when(interests.mine).thenAnswer((_) async => const Success({'int-spor', 'int-muzik'}));
    when(() => interests.save(any())).thenAnswer((_) async => const Success(null));
    final favorites = _MockFavoriteRepository();
    when(favorites.mine).thenAnswer(
      (_) async => Success([
        FavoriteItem(
          id: 'f1',
          type: FavoriteType.facility,
          targetId: 'g1',
          name: 'Millet Gençlik Spor Merkezi',
          createdAt: DateTime(2026, 12, 12),
          link: const AppLink(type: 'place', id: 'millet-gsm'),
        ),
        FavoriteItem(id: 'f2', type: FavoriteType.program, targetId: 'g2', createdAt: DateTime(2026, 6, 2)),
      ]),
    );
    when(() => app.current).thenReturn(const AppConfig());
    when(() => app.legalText(any())).thenAnswer((_) async => const Success('Metin'));
    when(profile.me).thenAnswer((_) async => const Success(demoUser));
    when(profile.stats).thenAnswer(
      (_) async => const Success(
        ProfileStats(
          totalBuanEarned: 24350,
          eventsAttended: 9,
          opportunitiesUsed: 7,
          districtRank: 14,
          badgeCount: 7,
          pendingPayments: 1,
          openSurveys: 2,
          featuredBadges: [
            FeaturedBadge(id: 'a', name: '7 Gün Seri', icon: 'flame', tone: 6),
            FeaturedBadge(id: 'b', name: 'Kültür Avcısı', icon: 'museum', tone: 4),
            FeaturedBadge(id: 'c', name: 'Kamp Ateşi', icon: 'campfire', tone: 2),
          ],
        ),
      ),
    );
    when(profile.preferences).thenAnswer((_) async => const Success(NotificationPrefs()));
    when(profile.documents).thenAnswer(
      (_) async => Success([UserDocument(id: 'b1', fileName: 'veli-izin.jpg', state: DocumentState.scanning, createdAt: DateTime(2026, 12, 2))]),
    );
    when(profile.children).thenAnswer(
      (_) async => const Success([ChildProfile(id: 'c1', displayName: 'Deniz S. E.', initial: 'D', age: 9, note: '2 aktif başvuru')]),
    );
    when(profile.childAddAvailable).thenAnswer((_) async => const Success(true));
    when(profile.accountOperations).thenAnswer((_) async => const Success(AccountOps.allOpen));
    when(profile.incomingChildApprovals).thenAnswer((_) async => const Success([]));
    when(profile.discountTypes).thenAnswer(
      (_) async => const Success([
        DiscountType(id: 'personel', name: 'Personel', requiredDocument: 'Personel kimlik kartı'),
        DiscountType(id: 'sehit-gazi', name: 'Şehit yakını', requiredDocument: 'Kimlik kartı'),
        DiscountType(id: 'yoksulluk', name: 'Yoksulluk belgesi', requiredDocument: 'SYDV belgesi'),
      ]),
    );
    when(profile.discounts).thenAnswer(
      (_) async => Success([
        UserDiscount(id: 'd1', typeId: 'ogrenci', typeName: 'Öğrenci', status: DiscountStatus.approved, validUntil: DateTime(2027, 6, 30)),
        const UserDiscount(id: 'd2', typeId: 'yoksulluk', typeName: 'Yoksulluk belgesi', status: DiscountStatus.rejected),
      ]),
    );
    when(coupons.wallet).thenAnswer(
      (_) async => Success(
        CouponWallet(
          balance: 30,
          items: [
            Coupon(id: 'k1', title: 'Raporla telafi kuponu', value: 30, source: 'Gürsu Havuzu iptali', expiresAt: DateTime(2026, 12, 31)),
            Coupon(
              id: 'k2',
              title: 'Gençlik Kampı erken kayıt',
              kind: CouponKind.percent,
              value: 15,
              used: true,
              usedAt: DateTime(2026, 9, 20),
            ),
          ],
        ),
      ),
    );
    when(coupons.movements).thenAnswer(
      (_) async => Success([CouponMovement(id: 'm', title: 'Telafi kuponu tanımlandı', date: DateTime(2026, 8, 29), value: 30)]),
    );
    when(support.tickets).thenAnswer(
      (_) async => Success([
        SupportTicket(
          id: 't',
          number: '24817',
          subject: 'Havuz soyunma dolabı',
          category: 'Tesis & Ekipman',
          createdAt: DateTime(2026, 10, 12),
        ),
      ]),
    );
    when(support.faq).thenAnswer((_) async => const Success([FaqItem(id: 'f', question: 'Soru?', answer: 'Cevap.')]));
    when(support.categories).thenAnswer(
      (_) async => const Success([
        SupportCategory(id: 'k1', name: 'Kayıt & Ödeme'),
        SupportCategory(id: 'k2', name: 'Tesis & Ekipman'),
      ]),
    );
    when(() => support.ticket(any())).thenAnswer(
      (_) async => Success(
        SupportTicketDetail(
          ticket: SupportTicket(id: 't1', number: '24817', subject: 'Havuz soyunma dolabı', createdAt: DateTime(2026, 10, 12)),
          description: 'Kilit bozuk.',
          messages: [SupportMessage(author: SupportAuthor.staff, text: 'Değiştirilecek.', createdAt: DateTime(2026, 10, 12, 14))],
        ),
      ),
    );
    sl
      ..registerSingleton<CacheStore>(cache)
      ..registerSingleton<ProfileRepository>(profile)
      ..registerSingleton<CouponRepository>(coupons)
      ..registerSingleton<SupportRepository>(support)
      ..registerSingleton<AppRepository>(app)
      ..registerSingleton<InterestsRepository>(interests)
      ..registerSingleton<FavoriteRepository>(favorites)
      ..registerSingleton<TrainingRepository>(training = _CountingTraining())
      ..registerSingleton<SurveyRepository>(surveys = _CountingSurveys())
      // Profil menüsünün "Firma paneli" satırı: mock servis yetkililik döndürmez.
      ..registerSingleton<FirmRepository>(FirmRepositoryImpl(firm = _CountingFirmService()));
  });

  Future<void> pump(
    WidgetTester tester,
    Widget view, {
    bool guest = false,
    bool dark = false,
    Size size = const Size(393, 852),
    ChildAccess? child,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = _FakeSession(cache, guest: guest);
    // Çocuk oturumu: erişim kapsamı (uygulamada GenclikApp kurar).
    ChildAccessController? access;
    if (child != null) {
      access = ChildAccessController(session: session, fetch: () async => Success(child));
      await access.refresh();
      addTearDown(access.dispose);
    }
    Widget scoped(Widget app) => access == null ? app : ChildAccessScope(controller: access, child: app);
    await tester.pumpWidget(
      scoped(MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: session),
          ChangeNotifierProvider<ThemeController>(create: (_) => ThemeController(cache)),
          ChangeNotifierProvider<ThemeColorController>(create: (_) => ThemeColorController(cache)),
          ChangeNotifierProvider<UiPrefsController>(create: (_) => UiPrefsController(cache)),
          ChangeNotifierProvider<LocaleController>(create: (_) => LocaleController(cache)),
        ],
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: view,
        ),
      )),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 4));
  }

  Future<List<String>> menuLabels(WidgetTester tester) async {
    final labels = <String>[];
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 12; i++) {
      labels.addAll(tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? ''));
      await tester.drag(list, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 100));
    }
    return labels;
  }

  testWidgets('çocuk oturumu: veliye ait uçlar (firma/yetkililigim, aidatlarim, anket/bekleyenler) hiç istenmez', (tester) async {
    final before = (firm.membershipsCalls, training.duesCalls, surveys.pendingCalls);
    final approvalsBefore = training.approvalsCalls;
    await pump(
      tester,
      const ProfileView(),
      child: const ChildAccess(isChild: true, permissions: ChildAccess.allPermissions, ageGroup: ChildAgeGroup.teen),
    );
    expect((firm.membershipsCalls, training.duesCalls, surveys.pendingCalls), before);
    expect(training.approvalsCalls, approvalsBefore, reason: 'antrenman/onay-bekleyenler çocukta 403: istenmez');
    // Sözleşme §4.1: çocuğun kendi profilinde yaş grubu etiketi.
    expect(find.descendant(of: find.byKey(const Key('profileAgeGroup')), matching: find.text('Genç üye')), findsOneWidget);
    await pump(tester, const ProfileView());
    expect(find.byKey(const Key('profileAgeGroup')), findsNothing);
    expect(firm.membershipsCalls, before.$1 + 1, reason: 'yetişkinde okunur');
    expect(training.duesCalls, before.$2 + 1);
    expect(training.approvalsCalls, approvalsBefore + 1, reason: 'yetişkinde onay bekleyen kayıtlar da okunur (Aidatlarım satırı)');
    expect(surveys.pendingCalls, before.$3 + 1);
  });

  testWidgets('çocuk oturumu: Aidatlarım onay bekleyen kayıt kartını istemez ve çizmez; yetişkinde çizer', (tester) async {
    training
      ..athletes = const Success([AthleteDues(id: 'a1', name: 'Ela', branch: 'Yüzme')])
      ..approvalList = const Success([TrainingApproval(athleteId: 's1', name: 'Deniz', branch: 'Judo', group: 'Minikler')]);
    final calls = training.approvalsCalls;
    await pump(
      tester,
      const DuesView(),
      child: const ChildAccess(isChild: true, permissions: ChildAccess.allPermissions, ageGroup: ChildAgeGroup.teen),
    );
    expect(training.approvalsCalls, calls);
    expect(find.text('Onayınızı bekleyen kayıt'), findsNothing);
    expect(find.text('Ela'), findsOneWidget);
    await pump(tester, const DuesView());
    expect(training.approvalsCalls, calls + 1);
    expect(find.text('Onayınızı bekleyen kayıt'), findsOneWidget);
    expect(find.text('Deniz'), findsOneWidget);
  });

  testWidgets('çocuk oturumu: profilde ödeme/kupon/indirim/çocuk/destek talebi satırı yok; izin kapalıysa puan yok', (tester) async {
    await pump(tester, const ProfileView(), child: const ChildAccess(isChild: true, permissions: {}));
    final labels = await menuLabels(tester);
    for (final hidden in [
      'Kuponlarım',
      'İndirim Tanımla',
      'Çocuk İşlemleri',
      'Destek',
      'Anketler',
      'Yasal metinler ve hesap silme',
      'Puanlarım',
    ]) {
      expect(labels, isNot(contains(hidden)), reason: hidden);
    }
    // Başvurularım salt okunur açık; yasal metinler (KVKK vb.) okunur, hesap silme yok.
    for (final shown in ['Başvurularım', 'Yasal metinler', 'Favorilerim', 'Hesap ayarları', 'Profilden çık']) {
      expect(labels, contains(shown), reason: shown);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('yetişkin profili aynı satırları gösterir (karşılaştırma)', (tester) async {
    await pump(tester, const ProfileView());
    final labels = await menuLabels(tester);
    for (final shown in ['Başvurularım', 'Kuponlarım', 'Çocuk İşlemleri', 'Puanlarım', 'Çıkış yap']) {
      expect(labels, contains(shown), reason: shown);
    }
  });

  testWidgets('çocuk oturumu: ayarlarda iletişim, oturumlar ve hesap silme yok; kişisel bilgi ve görünüm kalır', (tester) async {
    await pump(tester, const SettingsView(), child: const ChildAccess(isChild: true));
    final labels = await menuLabels(tester);
    expect(labels, isNot(contains('Telefon')));
    expect(labels, isNot(contains('HESAP')));
    expect(labels, contains('KİŞİSEL BİLGİLER'));
    expect(tester.takeException(), isNull);
  });

  final views = <String, (Widget, String)>{
    'profil': (const ProfileView(), 'Ayşe Su'),
    'ayarlar': (const SettingsView(), 'Hesap ayarları'),
    'indirim': (const DiscountsView(), 'Onaya gönder'),
    'cocuk': (const ChildrenView(), 'Deniz S. E.'),
    'kuponlar': (const CouponsView(), 'Raporla telafi kuponu'),
    'destek': (const SupportView(), '#24817 · Havuz soyunma dolabı'),
    'talep': (const TicketDetailView(id: 't1'), 'Değiştirilecek.'),
    'belgeler': (const DocumentsView(), 'veli-izin.jpg'),
    'ilgi alanlari': (const MyInterestsView(), '2 alan seçili'),
    'favoriler': (const FavoritesView(), 'Artık yayında değil'),
  };

  for (final MapEntry(key: name, value: (view, text)) in views.entries) {
    for (final (size, dark) in [(const Size(393, 852), false), (const Size(360, 800), true)]) {
      testWidgets('$name ${size.width.toInt()} ${dark ? 'koyu' : 'açık'} hatasız çizilir', (tester) async {
        await pump(tester, view, dark: dark, size: size);
        expect(tester.takeException(), isNull);
        expect(find.text(text), findsWidgets);
      });
    }
  }

  testWidgets('profil menüsünde Favorilerim satırı (liste okununca)', (tester) async {
    await pump(tester, const ProfileView());
    final row = find.text('Favorilerim');
    await tester.ensureVisible(row);
    expect(row, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('misafir profil varyantı', (tester) async {
    await pump(tester, const ProfileView(), guest: true);
    expect(tester.takeException(), isNull);
    expect(find.text('Misafir olarak geziyorsun'), findsOneWidget);
    expect(find.text('Kayıt ol, 500 BUAN kap'), findsOneWidget);
  });

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text).first;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('ayarlar: telefon sheet açılır, geçersiz numara uyarısı', (tester) async {
    await pump(tester, const SettingsView());
    await tapText(tester, 'Telefon');
    expect(find.text('Telefonunu değiştir'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '0212');
    await tapText(tester, 'Kod gönder');
    expect(find.textContaining('Geçerli bir cep telefonu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ayarlar (canlı tercih): ticari izin ve kanallar; izin kapalıyken kanallar pasif', (tester) async {
    final repo = sl<ProfileRepository>();
    when(repo.preferences).thenAnswer((_) async => const Success(NotificationPrefs(channels: NotificationChannels())));
    addTearDown(() => when(repo.preferences).thenAnswer((_) async => const Success(NotificationPrefs())));
    await pump(tester, const SettingsView());
    expect(find.text('Kampanya ve duyurular'), findsOneWidget);
    expect(find.text('Seri hatırlatıcı'), findsNothing);
    final email = find.widgetWithText(SettingsSwitchRow, 'E-posta');
    await tester.scrollUntilVisible(email, 200, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<SettingsSwitchRow>(email).onChanged, isNull);
    expect(find.widgetWithText(SettingsSwitchRow, 'WhatsApp'), findsNothing); // WhatsApp kanalı ayarlarda yok
    expect(tester.widget<SettingsSwitchRow>(find.widgetWithText(SettingsSwitchRow, 'Kampanya ve duyurular')).onChanged, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ayarlar: English seçilince arayüz dili ve sunucudaki tercih güncellenir', (tester) async {
    final repo = sl<ProfileRepository>();
    when(() => repo.updatePreferences(any())).thenAnswer((_) async => const Success(null));
    await pump(tester, const SettingsView());
    final locale = Provider.of<LocaleController>(tester.element(find.byType(SettingsView)), listen: false);
    addTearDown(() => cache.writeString('pref.locale', 'tr')); // sonraki testler Türkçe kalsın
    final english = find.text('English');
    final list = find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(english, 300, scrollable: list);
    await tester.ensureVisible(english);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(english);
    await tester.pump(const Duration(milliseconds: 300));
    expect(locale.code, 'en');
    verify(() => repo.updatePreferences(any(that: isA<NotificationPrefs>().having((p) => p.language, 'language', 'en')))).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('destek: yasal metin sheet içinde açılır', (tester) async {
    await pump(tester, const SupportView());
    // Form zorunlu alan açıklamalarıyla uzadı: yasal bölüm listenin sonunda, önce görünür olmalı.
    await tester.scrollUntilVisible(find.text('KVKK Aydınlatma Metni'), 300, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'KVKK Aydınlatma Metni');
    expect(find.text('Metin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('destek: konu API listesinden seçilir, başlık ve mesajla gönderilir (tür sekmesi yok)', (tester) async {
    final support = sl<SupportRepository>() as MockSupportRepository;
    when(
      () => support.submit(
        categoryId: any(named: 'categoryId'),
        subject: any(named: 'subject'),
        message: any(named: 'message'),
        attachmentPath: any(named: 'attachmentPath'),
        attachmentName: any(named: 'attachmentName'),
      ),
    ).thenAnswer(
      (_) async => Success(
        SupportTicket(id: 'n', number: '25010', subject: 'Dolap kilidi', category: 'Tesis & Ekipman', createdAt: DateTime(2026, 12, 16)),
      ),
    );
    await pump(tester, const SupportView());
    expect(find.text('Şikâyet'), findsNothing);
    expect(find.text('Seç'), findsOneWidget);
    // Konu seçilmeden gönderilmez.
    await tapText(tester, 'Gönder');
    expect(find.text('Bir konu seç'), findsOneWidget);

    final topicField = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(topicField);
    await tester.pump();
    await tester.tap(topicField);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kayıt & Ödeme'), findsWidgets);
    await tester.tap(find.text('Tesis & Ekipman').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Bir konu seç'), findsNothing);

    await tester.enterText(find.byType(TextField).at(0), 'Dolap kilidi');
    await tester.enterText(find.byType(TextField).at(1), 'Fethiye havuzunda 112 numaralı dolap açılmıyor.');
    await tapText(tester, 'Gönder');
    verify(
      () => support.submit(
        categoryId: 'k2',
        subject: 'Dolap kilidi',
        message: 'Fethiye havuzunda 112 numaralı dolap açılmıyor.',
        attachmentPath: null,
        attachmentName: null,
      ),
    ).called(1);
    expect(find.text('#25010 · Dolap kilidi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('destek: konular alınamazsa uyarı çıkar, gönder kapalı', (tester) async {
    final support = sl<SupportRepository>() as MockSupportRepository;
    final topics = (await support.categories()).dataOrNull!;
    when(support.categories).thenAnswer((_) async => const Failure(ServerException()));
    // Sahte depo bütün testlerde ortak: konular sonraki testler için geri gelir.
    addTearDown(() => when(support.categories).thenAnswer((_) async => Success(topics)));
    await pump(tester, const SupportView());
    expect(find.text('Destek konuları şu an alınamıyor. Biraz sonra yeniden dene.'), findsOneWidget);
    expect(find.text('#24817 · Havuz soyunma dolabı'), findsOneWidget);
    await tapText(tester, 'Gönder');
    verifyNever(
      () => support.submit(
        categoryId: any(named: 'categoryId'),
        subject: any(named: 'subject'),
        message: any(named: 'message'),
        attachmentPath: any(named: 'attachmentPath'),
        attachmentName: any(named: 'attachmentName'),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('profil: Fırsatlarım satırı yok, ilçe sırası karosu var', (tester) async {
    await pump(tester, const ProfileView());
    expect(find.text('Fırsatlarım'), findsNothing);
    expect(find.text('14.'), findsOneWidget);
    expect(find.text('İlçe sıralaman'), findsOneWidget);
  });

  testWidgets('profil: İlgi alanlarım satırı seçim okununca var, okunamazsa yok', (tester) async {
    final repo = sl<InterestsRepository>();
    await pump(tester, const ProfileView());
    expect(find.text('İlgi alanlarım'), findsOneWidget);

    when(repo.mine).thenAnswer((_) async => const Failure(NotFoundException()));
    addTearDown(() => when(repo.mine).thenAnswer((_) async => const Success({'int-spor', 'int-muzik'})));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const ProfileView());
    expect(find.text('İlgi alanlarım'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ilgi alanlarım: değişmeden Kaydet pasif; seçilince tam liste yazılır', (tester) async {
    final repo = sl<InterestsRepository>();
    clearInteractions(repo);
    await pump(tester, const MyInterestsView());
    final save = find.widgetWithText(AppButton, 'Kaydet');
    expect(tester.widget<AppButton>(save).onPressed, isNull);
    await tester.tap(find.text('Gezi'));
    await tester.pump();
    expect(find.text('3 alan seçili'), findsOneWidget);
    expect(tester.widget<AppButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    verify(() => repo.save({'int-spor', 'int-muzik', 'int-gezi'})).called(1);
    expect(find.text('İlgi alanların kaydedildi.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ayarlar: kişisel bilgiler (ad soyad, doğum tarihi, cinsiyet) yalnız okunur', (tester) async {
    final repo = sl<ProfileRepository>();
    when(repo.me).thenAnswer((_) async => Success(demoUser.copyWith(birthDate: DateTime(2006, 4, 12), gender: Gender.female)));
    addTearDown(() => when(repo.me).thenAnswer((_) async => const Success(demoUser)));
    await pump(tester, const SettingsView());
    expect(find.text('KİŞİSEL BİLGİLER'), findsOneWidget);
    expect(find.text('Ayşe Su'), findsOneWidget);
    expect(find.text('12 Nisan 2006'), findsOneWidget);
    expect(find.text('Kadın'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ayarlar: doğum tarihi ve cinsiyet bilinmiyorsa satırları yok', (tester) async {
    await pump(tester, const SettingsView());
    expect(find.text('Ad soyad'), findsOneWidget);
    expect(find.text('Doğum tarihi'), findsNothing);
    expect(find.text('Cinsiyet'), findsNothing);
  });

  testWidgets('destek (yasal): açılınca yasal metinler bölümüne kayar', (tester) async {
    await pump(tester, const SupportView(legal: true));
    // Bölüm listenin sonunda: önce sona atlanır, sonraki karede başına kaydırılır (testte kare ancak pump ile ilerler).
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('YASAL METİNLER').hitTestable(), findsOneWidget);
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('profil: çıkış onay sayfası', (tester) async {
    await pump(tester, const ProfileView());
    await tapText(tester, 'Çıkış yap');
    expect(find.text('Çıkış yapmak istiyor musun?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('çocuk: 18 yaş üstü uyarısı', (tester) async {
    await pump(tester, const ChildrenView());
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '10000000146');
    await tester.enterText(fields.at(1), '02052007');
    await tapText(tester, 'MERNİS ile doğrula ve ekle');
    expect(find.text('Bu kişi 18 yaşını doldurmuş; kendi hesabını açabilir.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('çocuk: veli beyanı işaretlenmeden gönderilmez', (tester) async {
    await pump(tester, const ChildrenView());
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '10000000146');
    await tester.enterText(fields.at(1), '10032019');
    await tapText(tester, 'MERNİS ile doğrula ve ekle');
    expect(find.text('Veli beyanını onaylamalısın.'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(find.text('Veli beyanını onaylamalısın.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('B4 · Çocuk İşlemleri → çocuğun ekranı', () {
    late FakeChildManagementRepository management;
    setUp(() {
      management = FakeChildManagementRepository();
      sl.registerSingleton<ChildManagementRepository>(management);
    });
    tearDown(() => sl.unregister<ChildManagementRepository>());

    Future<GoRouter> pumpRouter(WidgetTester tester, String start) async {
      tester.view.physicalSize = const Size(393, 1600) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: start,
        routes: [
          GoRoute(
            path: Routes.children,
            builder: (_, s) => ChildrenView(openSingle: s.uri.queryParameters['bildirim'] == '1'),
            routes: [GoRoute(path: ':id', builder: (_, s) => Scaffold(body: Text('detay ${s.pathParameters['id']}')))],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SessionController>.value(value: _FakeSession(cache, guest: false)),
            ChangeNotifierProvider<UiPrefsController>(create: (_) => UiPrefsController(cache)),
          ],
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
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
      return router;
    }

    testWidgets('sitedeki gibi: başta çıkış istekleri, satırda "Çocuk profili ve cihazlar" çocuğun ekranını açar', (tester) async {
      await pumpRouter(tester, Routes.children);
      expect(find.text('Profilden çıkış istekleri'), findsOneWidget);
      expect(find.text('Deniz S. E. · Redmi Note 13'), findsOneWidget);
      expect(find.text('Çocuk profili ve cihazlar'), findsOneWidget);
      await tester.tap(find.byKey(const Key('childProfile-c1')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('detay c1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bildirimden (`?bildirim=1`) tek çocuk: doğrudan onun ekranı; geri liste', (tester) async {
      final router = await pumpRouter(tester, Routes.childrenFromNotification);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('detay c1'), findsOneWidget);
      router.pop();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Çocuk profili ve cihazlar'), findsOneWidget);
    });

    testWidgets('bildirimsiz açılışta tek çocuk olsa da liste kalır', (tester) async {
      await pumpRouter(tester, Routes.children);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('detay c1'), findsNothing);
    });
  });
}

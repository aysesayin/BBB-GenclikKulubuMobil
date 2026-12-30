// Mobil E2E giriş noktası: uygulamayı `lib/main.dart` ile aynı sırayla açar; isteğe bağlı olarak oturumu girişten
// geçmeden kurar (test seam'i). Yalnız integration_test/ altında: normal derlemelerin (flutter run/build) giriş noktası
// lib/main.dart'tır, bu dosya oraya hiç girmez.
//
// Neden seam: uygulamada vatandaş girişi Bursa Hesabı (OIDC) penceresindedir ve yerel geliştirme API'siyle
// çalışmaz. Web E2E'si de girişi atlar (`girisYap`: OTP ile API oturumu, refresh token tarayıcıya). Burada da
// OTP oturumunun jetonları uygulamanın güvenli deposuna ve oturumuna **gerçek girişin yazdığı biçimde** yazılır
// (LiveAuthService._complete + LoginViewModel._handle: saveTokens(bitiş, oturum kimliği) → profil ad/soyad →
// SessionController.signIn → onboarding görüldü).
import 'dart:async';

import 'package:bbb_genclik_kulubu_app/app.dart';
import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/services/connectivity_service.dart';
import 'package:bbb_genclik_kulubu_app/core/services/crash_reporter.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/tour/app_tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/api.dart';

/// Testin uygulamaya verdiği oturum: [session] API jetonları (OTP ya da çocuk bağlama), kullanıcı API'den okunur.
class E2eSignIn {
  const E2eSignIn(this.session);

  final ApiSession session;
}

/// Uygulamayı açar ve ilk kareleri bekler. [signIn] null → misafir (onboarding görülmüş, karşılama ekranından).
/// [themeMode] açık/koyu sabitlenir (web `temaCookieKoy`). Önceki koşunun yerel verisi (SharedPreferences, güvenli
/// depo, API önbelleği) her açılışta silinir: senaryolar cihazda kalmış oturuma bağlı olmasın.
Future<void> startApp(WidgetTester tester, {E2eSignIn? signIn, ThemeMode themeMode = ThemeMode.light}) async {
  if (!ApiConfig.liveBaseUrl.startsWith('http://10.0.2.2') && !const bool.fromEnvironment('E2E_UZAK_API')) {
    // Yanlışlıkla canlı API'ye (genclik.bursa.bel.tr) yazılmasın: senaryolar veri kurar ve siler.
    throw StateError("LIVE_API_BASE yerel E2E API'si değil (${ApiConfig.liveBaseUrl}). Bkz. integration_test/readme.dart");
  }
  // main.dart: ENV/BACKEND define'ları. E2E her zaman canlı istemciyle (yerel API) koşar.
  ApiConfig.env = AppEnv.dev;
  ApiConfig.backend = ApiBackend.live;
  ApiConfig.useMock = false;
  svg.cache.maximumSize = 500;

  // Aynı testte ikinci açılış: önceki uygulama ağacı (yönlendirici, dinleyiciler) önce kaldırılır, sonra DI sıfırlanır.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  if (sl.isRegistered<SessionController>()) await sl.reset();
  LoadableViewModel.clearMemo();
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await const FlutterSecureStorage(iOptions: SecureStorage.iosOptions).deleteAll();

  await Future.wait([initializeDateFormatting('tr'), initializeDateFormatting('en'), setupLocator()]);
  installCrashHandlers(sl<CrashReporter>());
  await sl<CacheStore>().clearApiCache();

  final session = sl<SessionController>();
  await sl<LocaleController>().setCode('tr');
  await sl<ThemeController>().setMode(themeMode);
  await session.markOnboardingSeen();
  await session.markPermissionsShown();
  // Tanıtım turu senaryoların dokunuşlarını kesmesin (kendi widget testi var).
  await sl<CacheStore>().writeBool(AppTour.storeKey, value: true);
  if (signIn != null) await _seedSession(signIn.session);

  // main.dart ile aynı: geri yükleme ve bağlantı izleme ilk kareyi beklemez (push E2E'de kapalı: FCM define'ı yok).
  unawaited(session.restore());
  unawaited(sl<ConnectivityService>().start());

  await tester.pumpWidget(const GenclikApp());
  await settle(tester);
}

/// Gerçek girişin yazdığı kayıtlar: jetonlar (bitiş + oturum kimliği) → profil → oturum.
Future<void> _seedSession(ApiSession s) async {
  await sl<SecureStorage>().saveTokens(access: s.access, refresh: s.refresh, accessExpiry: s.accessExpiry, sessionId: s.sessionId);
  final me = await apiExpect('profil', session: s, ok: {200});
  final p = me.map;
  await sl<SessionController>().signIn(
    accessToken: s.access,
    refreshToken: s.refresh,
    user: SessionUser(id: (p['id'] ?? '') as String, firstName: (p['ad'] ?? '') as String, lastName: (p['soyad'] ?? '') as String),
  );
}

/// Ağ istekli ekranlar için `pumpAndSettle` yerine: süren animasyon (iskelet parıltısı, sonsuz döngü) yüzünden
/// pumpAndSettle zaman aşımına düşebilir; burada en çok [max] boyunca kare kare ilerlenir.
Future<void> settle(WidgetTester tester, {Duration max = const Duration(seconds: 3)}) async {
  final end = DateTime.now().add(max);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

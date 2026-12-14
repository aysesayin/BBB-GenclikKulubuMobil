import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_celebration.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/celebration/buan_celebration_presenter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kutlama ne zaman sorulur: sessiz yolda (açılış, giriş, ödeme) gelen tetik bekler ve o yoldan çıkılınca sorulur;
/// görev ekranından çıkınca sorulur. Kartın kendisi burada açılmaz (yanıt boş), yalnız sorgular sayılır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SessionController session;
  late String path;
  late int fetches;
  late BuanCelebrationPresenter presenter;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
    await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'u', firstName: 'A', lastName: 'B'));
    path = Routes.splash;
    fetches = 0;
    presenter = BuanCelebrationPresenter(
      session: session,
      fetch: () async {
        fetches++;
        return const Success(BuanCelebration(items: [], total: 0));
      },
      markSeen: (_) async => const Success(null),
      context: () => null,
      location: () => path,
    );
  });

  tearDown(() => presenter.dispose());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// app.dart'taki yönlendirici dinleyicisi gibi: ekrandaki yol değişir, presenter'a bildirilir.
  Future<void> go(String to) async {
    path = to;
    presenter.onRoute(to);
    await settle();
  }

  test('açılıştaki soru açılış ekranındayken bekler, Keşfet açılınca sorulur', () async {
    await go(Routes.splash);
    presenter.start();
    await settle();
    expect(fetches, 0);

    await go(Routes.home);
    expect(fetches, 1);

    // Bekleyen tetik tüketildi: sonraki yol değişimi yeniden sormaz.
    await go(Routes.notifications);
    expect(fetches, 1);
  });

  test('ödeme ekranında gelen tetik ertelenir, ödemeden çıkınca sorulur', () async {
    await go(Routes.home);
    await go(Routes.payment); // push ile açılan ödeme ekranı
    presenter.check(force: true); // ör. SMS uygulamasından dönüş (öne geliş)
    await settle();
    expect(fetches, 0);

    await go(Routes.purchase); // ödemeden satın al ekranına dönüş: hâlâ sessiz
    expect(fetches, 0);

    await go(Routes.applications);
    expect(fetches, 1);
  });

  test('bekleyen tetik yokken sessiz yoldan çıkmak sormaz', () async {
    await go(Routes.login);
    await go(Routes.home);
    expect(fetches, 0);
  });

  test('push ile açılan görev ekranından çıkınca sorulur', () async {
    await go(Routes.buan);
    await go(Routes.watchEarn);
    expect(fetches, 0);
    await go(Routes.buan);
    expect(fetches, 1);
  });

  test('yönlendirme oturmadan (boş yol) kart açılmaz', () {
    expect(BuanCelebrationPresenter.isQuiet(''), isTrue);
    expect(BuanCelebrationPresenter.isQuiet(Routes.payment), isTrue);
    expect(BuanCelebrationPresenter.isQuiet(Routes.home), isFalse);
  });
}

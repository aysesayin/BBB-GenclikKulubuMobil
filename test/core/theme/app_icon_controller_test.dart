import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_icon_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Telefona bildirilen ikonları kaydeder.
class FakeAppIconPlatform extends AppIconPlatform {
  FakeAppIconPlatform({this.isSupported = true});

  final bool isSupported;
  final applied = <AppIconChoice>[];

  @override
  bool get supported => isSupported;

  @override
  Future<void> apply(AppIconChoice icon) async => applied.add(icon);
}

/// Uygulama ikonu: kişinin seçimi önceliklidir, "Otomatik" panelin seçimine uyar; ikisi de cihazda kalır.
void main() {
  late CacheStore cache;
  late FakeAppIconPlatform platform;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    platform = FakeAppIconPlatform();
  });

  test('ilk açılış: Otomatik, panel seçimi yok → normal ikon', () async {
    final c = AppIconController(cache, platform: platform);
    expect(c.choice, isNull);
    expect(c.site, AppIconChoice.standard);
    expect(c.icon, AppIconChoice.standard);
    await c.refreshSite();
    expect(platform.applied, [AppIconChoice.standard], reason: 'açılışta her zaman bildirilir (yerel taraf aynıysa bir şey yapmaz)');
  });

  test('panelin seçimi okunur, uygulanır ve bir sonraki açılışta hemen gelir', () async {
    final c = AppIconController(cache, platform: platform, fetchSite: () async => AppIconChoice.winter);
    var notified = 0;
    c.addListener(() => notified++);
    await c.refreshSite();
    expect(c.icon, AppIconChoice.winter);
    expect(platform.applied, [AppIconChoice.winter]);
    expect(notified, 1);

    await c.refreshSite();
    expect(notified, 1, reason: 'aynı seçim: yeniden çizim yok');
    expect(AppIconController(cache, platform: platform).site, AppIconChoice.winter, reason: 'cihazda saklanır');
  });

  test('panel okunamazsa son bilinen kalır, yine de telefona bildirilir', () async {
    AppIconChoice? answer = AppIconChoice.national;
    final c = AppIconController(cache, platform: platform, fetchSite: () async => answer);
    await c.refreshSite();
    answer = null;
    await c.refreshSite();
    expect(c.site, AppIconChoice.national);
    expect(platform.applied, [AppIconChoice.national, AppIconChoice.national]);
  });

  test('kişinin seçimi panelin önüne geçer ve kalıcıdır; Otomatik panele döner', () async {
    final c = AppIconController(cache, platform: platform, fetchSite: () async => AppIconChoice.religious);
    await c.refreshSite();
    await c.setChoice(AppIconChoice.celebration);
    expect(c.icon, AppIconChoice.celebration);
    expect(platform.applied.last, AppIconChoice.celebration);
    expect(AppIconController(cache).choice, AppIconChoice.celebration);

    // Panel değişse de kişinin seçimi kalır.
    await c.refreshSite();
    expect(platform.applied.last, AppIconChoice.celebration);

    await c.setChoice(null);
    expect(c.icon, AppIconChoice.religious);
    expect(platform.applied.last, AppIconChoice.religious);
    expect(AppIconController(cache).choice, isNull);
  });

  test('tanınmayan kayıtlı değer yok sayılır', () async {
    SharedPreferences.setMockInitialValues({'pref.appIcon': 'GOKKUSAGI', 'pref.siteAppIcon': 'YOK'});
    final c = AppIconController(await CacheStore.create(), platform: platform);
    expect(c.choice, isNull);
    expect(c.site, AppIconChoice.standard);
  });

  test('kodlar yerel tarafla ve panelle aynı; küçük görsel adı koddan', () {
    expect([for (final c in AppIconChoice.values) c.code], ['VARSAYILAN', 'KIS', 'MILLI', 'DINI', 'KUTLAMA']);
    expect(AppIconChoice.national.asset, 'assets/images/app_icons/milli.png');
  });

  group('LiveAppService.siteAppIconFrom (GET tema)', () {
    test('uygulamaIkonu okunur', () {
      expect(LiveAppService.siteAppIconFrom({'uygulamaIkonu': 'KIS'}), AppIconChoice.winter);
      expect(LiveAppService.siteAppIconFrom({'uygulamaIkonu': 'KUTLAMA'}), AppIconChoice.celebration);
    });

    test('alan yoksa (eski sunucu) ya da bu sürümün tanımadığı ikonsa normal ikon', () {
      expect(LiveAppService.siteAppIconFrom(<String, dynamic>{}), AppIconChoice.standard);
      expect(LiveAppService.siteAppIconFrom({'uygulamaIkonu': 'YENI_DONEM'}), AppIconChoice.standard);
      expect(LiveAppService.siteAppIconFrom({'uygulamaIkonu': null}), AppIconChoice.standard);
    });
  });
}

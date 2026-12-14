import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/content_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockContentService extends Mock implements ContentService {}

SitePopup _popup(String id, {PopupAudience audience = PopupAudience.everyone, PopupFrequency frequency = PopupFrequency.everyVisit, int days = 0}) =>
    SitePopup(id: id, title: 'Başlık $id', audience: audience, frequency: frequency, frequencyDays: days);

void main() {
  late _MockContentService service;
  late CacheStore cache;
  var now = DateTime(2026, 12, 11, 10);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await CacheStore.create();
    service = _MockContentService();
    now = DateTime(2026, 12, 11, 10);
    ContentRepositoryImpl.resetRunForTest();
  });

  ContentRepositoryImpl repo() => ContentRepositoryImpl(service, cache, now: () => now);

  void serve(List<SitePopup> list) => when(() => service.popups(any())).thenAnswer((_) async => Success(list));

  test('kitle: misafir/üye süzgeci; öncelik sırasında ilk uygun', () async {
    serve([_popup('uye', audience: PopupAudience.member), _popup('misafir', audience: PopupAudience.guest), _popup('herkes')]);
    expect((await repo().popupFor('anasayfa', signedIn: false))?.id, 'misafir');
    expect((await repo().popupFor('anasayfa', signedIn: true))?.id, 'uye');
  });

  test('HER_ZIYARET uygulama oturumunda bir kez; BIR_KEZ cihazda bir kez', () async {
    final r = repo();
    serve([_popup('a')]);
    expect((await r.popupFor('anasayfa', signedIn: false))?.id, 'a');
    await r.markPopupShown('a');
    expect(await r.popupFor('anasayfa', signedIn: false), isNull);
    ContentRepositoryImpl.resetRunForTest();
    expect((await repo().popupFor('anasayfa', signedIn: false))?.id, 'a', reason: 'yeni uygulama oturumu');

    serve([_popup('b', frequency: PopupFrequency.once)]);
    await r.markPopupShown('b');
    ContentRepositoryImpl.resetRunForTest();
    expect(await repo().popupFor('anasayfa', signedIn: false), isNull);
  });

  test('GUNDE_BIR ertesi yerel gün; KAPATINCA_N_GUN kapatıldıktan N gün sonra', () async {
    serve([_popup('g', frequency: PopupFrequency.oncePerDay)]);
    await repo().markPopupShown('g');
    ContentRepositoryImpl.resetRunForTest();
    now = DateTime(2026, 12, 11, 23, 59);
    expect(await repo().popupFor('x', signedIn: false), isNull);
    now = DateTime(2026, 12, 12, 0, 1);
    expect((await repo().popupFor('x', signedIn: false))?.id, 'g');

    serve([_popup('k', frequency: PopupFrequency.hideDaysAfterClose, days: 7)]);
    expect((await repo().popupFor('x', signedIn: false))?.id, 'k', reason: 'kapatılmadıkça her oturum');
    await repo().markPopupClosed('k');
    now = now.add(const Duration(days: 6, hours: 23));
    expect(await repo().popupFor('x', signedIn: false), isNull);
    now = now.add(const Duration(hours: 1));
    expect((await repo().popupFor('x', signedIn: false))?.id, 'k');
  });

  test('çizilemeyen popup atlanır; kayıt "user." öneksiz (çıkışta silinmez)', () async {
    serve([const SitePopup(id: 'bos'), const SitePopup(id: 'gorselsiz', title: 'x', format: PopupFormat.image), _popup('dolu')]);
    final r = repo();
    expect((await r.popupFor('x', signedIn: false))?.id, 'dolu');
    await r.markPopupShown('dolu');
    expect(cache.readJson(ContentRepositoryImpl.popupKey)?['dolu'], isA<Map>());
    expect(ContentRepositoryImpl.popupKey.startsWith('user.'), isFalse);
  });

  test('kapatılan banner bir daha gelmez', () async {
    when(() => service.banners()).thenAnswer(
      (_) async => const Success([
        SiteBanner(id: 'b1', kind: SiteBannerKind.strip, text: 'a', dismissible: true),
        SiteBanner(id: 'b2', kind: SiteBannerKind.strip, text: 'b'),
      ]),
    );
    final r = repo();
    await r.dismissBanner('b1');
    expect((await r.banners()).dataOrNull!.map((b) => b.id), ['b2']);
  });
}

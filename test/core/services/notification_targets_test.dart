import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/push/push_payload.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/models/notifications/app_notification.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view/buan_view.dart';
import 'package:bbb_genclik_kulubu_app/features/content/view/news_view.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view/event_list_view.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view/home_view.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/view/opportunity_list_view.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view/applications_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Panel › Bildirimler › Genel bildirim (`GENEL_DUYURU`): yöneticinin seçtiği hedef yol (web
/// `docs/entegrasyon/mobil-bildirim.md` §3) hem push'a dokununca hem bildirim merkezindeki satırda aynı sayfayı açar.
void main() {
  const targets = {
    '/etkinlikler': Routes.events,
    '/programlar': Routes.home, // sitedeki program listesi; mobilde Keşfet
    '/firsatlar': Routes.opportunities,
    '/duyurular': Routes.announcements,
    '/buan': Routes.buan,
    '/hesabim/basvurular': Routes.applications,
  };

  Map<String, dynamic> announcement(String? target) => {
    'bildirimId': 'g1',
    'olayKodu': 'GENEL_DUYURU',
    'kanal': 'UYGULAMA_ICI',
    'baslik': 'Yaz dönemi kayıtları açıldı',
    'icerik': 'Ayrıntılar uygulamada.',
    'hedefBaglanti': target,
  };

  test('push dokunuşu hedef yolun sayfasını açar', () {
    targets.forEach((path, route) {
      expect(PushPayload.fromData(announcement(path)).route, route, reason: path);
    });
  });

  test('bildirim merkezindeki satır aynı sayfayı açar', () {
    targets.forEach((path, route) {
      final link = NotificationMappers.notification(announcement(path)).link;
      expect(link, isNotNull, reason: path);
      expect(routeForLink(link!), route, reason: path);
    });
  });

  test('son eğik çizgi ve sorgu yok sayılır', () {
    expect(PushPayload.fromData(announcement('/firsatlar/?kaynak=panel')).route, Routes.opportunities);
    expect(routeForLink(NotificationMappers.link(announcement('/duyurular/'))!), Routes.announcements);
  });

  test('hedefsiz genel duyuru: push bildirim merkezini açar, satırın gideceği yer yok', () {
    expect(PushPayload.fromData(announcement(null)).route, Routes.notifications);
    expect(NotificationMappers.notification(announcement(null)).link, isNull);
  });

  group('fırsat olayları (web docs/entegrasyon/mobil-firsat.md › Bildirimler)', () {
    Map<String, dynamic> event(String code) => {
      'bildirimId': 'f1',
      'olayKodu': code,
      'kanal': 'UYGULAMA_ICI',
      'baslik': 'Favori fırsatın bitiyor',
      'icerik': 'Son gün yarın.',
      'hedefBaglanti': '/hesabim/favoriler?tur=firsat',
    };

    test('FIRSAT_FAVORI_BITIYOR / STOK_AZ: fırsat ikonu; push ve satır Favoriler › Fırsatlar sekmesini açar', () {
      for (final code in ['FIRSAT_FAVORI_BITIYOR', 'FIRSAT_FAVORI_STOK_AZ']) {
        final n = NotificationMappers.notification(event(code));
        expect(n.category, NotificationCategory.opportunity, reason: code);
        expect(n.icon, 'tag', reason: code);
        expect(routeForLink(n.link!), Routes.favoritesTab('firsat'), reason: code);
        expect(PushPayload.fromData(event(code)).route, Routes.favoritesTab('firsat'), reason: code);
      }
    });

    test('bilinmeyen Favoriler sekmesi düz Favoriler’e düşer', () {
      final j = {...event('FIRSAT_FAVORI_BITIYOR'), 'hedefBaglanti': '/hesabim/favoriler?tur=xyz'};
      expect(routeForLink(NotificationMappers.link(j)!), Routes.favorites);
      expect(PushPayload.fromData(j).route, Routes.favorites);
    });

    test('fırsat detayı sitedeki slug adresiyle açılır', () {
      final j = {...event('GENEL_DUYURU'), 'hedefBaglanti': '/firsatlar/kahve-indirimi'};
      expect(routeForLink(NotificationMappers.link(j)!), Routes.opportunityBySlug('kahve-indirimi'));
      expect(PushPayload.fromData(j).route, Routes.opportunityBySlug('kahve-indirimi'));
    });
  });

  group('uygulamanın yönlendiricisinde', () {
    late GoRouter router;

    setUpAll(() async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      router = createRouter(SessionController(secure: SecureStorage(), cache: await CacheStore.create()));
    });
    tearDownAll(() => router.dispose());

    /// [route] için yönlendiricinin kuracağı ekran.
    Widget pageFor(BuildContext context, String route) {
      final matches = router.configuration.findMatch(Uri.parse(route));
      expect(matches.isError, isFalse, reason: route);
      final leaf = matches.last;
      final state = leaf.buildState(router.configuration, matches, metadata: const {});
      return leaf.route.builder!(context, state);
    }

    testWidgets('her hedef beklenen ekrana düşer', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final context = tester.element(find.byType(SizedBox));
      final pages = {for (final route in targets.values) route: pageFor(context, route)};

      expect(pages[Routes.events], isA<EventListView>());
      expect(pages[Routes.home], isA<HomeView>());
      expect(pages[Routes.opportunities], isA<OpportunityListView>());
      expect(pages[Routes.announcements], isA<NewsView>().having((v) => v.kind, 'tür', NewsKind.announcement));
      expect(pages[Routes.buan], isA<BuanView>());
      expect(pages[Routes.applications], isA<ApplicationsView>());
    });
  });
}

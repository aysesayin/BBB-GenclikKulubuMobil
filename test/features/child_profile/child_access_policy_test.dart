import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/child_access_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/child_access_policy.dart';
import 'package:bbb_genclik_kulubu_app/features/child_profile/child_profile_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _closed = ChildAccess(isChild: true, permissions: {});
const _open = ChildAccess(isChild: true, permissions: ChildAccess.allPermissions);

/// Çocuk oturumu yol tablosu (ChildAccessPolicy) ve router koruması.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const parentOnly = [
    Routes.purchase,
    Routes.payment,
    '/basvuru/p1',
    '/seans/s1',
    '${Routes.applications}/k1', // kayıt ayrıntısı (başvuru formu, belgeler, onaylar)
    Routes.discounts,
    Routes.children,
    Routes.documents,
    Routes.coupons,
    '/profil/destek/t1', // destek talebi ayrıntısı
    Routes.surveys,
    '/profil/anketler/a1',
    Routes.dues,
    Routes.activeSessions,
    Routes.consents,
    Routes.qualifications,
    Routes.myInterests,
    Routes.deleteRequested,
    Routes.firmPanel,
    Routes.firmInvite,
    Routes.invite,
    Routes.register, // site: çocuk oturumunda kayıt (yeni hesap) veliye ait
  ];

  const byPermission = {
    Routes.market: ChildPermission.gift,
    '/buan/pazar/h1': ChildPermission.gift,
    Routes.myGifts: ChildPermission.gift,
    Routes.buan: ChildPermission.buan,
    Routes.league: ChildPermission.buan,
    Routes.dailySpin: ChildPermission.buan,
    '/buan/gorev/takip-et': ChildPermission.buan,
    Routes.points: ChildPermission.buan,
    Routes.pointMovements: ChildPermission.buan,
    Routes.games: ChildPermission.game,
    GameRoutes.sudoku: ChildPermission.game,
    Routes.opportunities: ChildPermission.opportunity,
    Routes.myOpportunities: ChildPermission.opportunity,
    '/firsat/o1': ChildPermission.opportunity,
    '/firsat/o1/yakalandi': ChildPermission.opportunity,
  };

  const open = [
    Routes.home,
    Routes.card,
    Routes.turnstile,
    Routes.profile,
    Routes.settings,
    Routes.favorites,
    Routes.ratings,
    Routes.reportCard,
    Routes.notifications,
    Routes.events,
    '/etkinlik/e1',
    Routes.pools,
    Routes.sportsSchools,
    Routes.news,
    Routes.faq,
    Routes.search,
    Routes.childBlocked,
    Routes.childSignOut,
    // Başvurularım listesi salt okunur açık (`kayitlarim`); destek sayfası SSS + yasal metinlerle açık.
    Routes.applications,
    '${Routes.applications}?durum=aktif',
    Routes.support,
    Routes.supportLegal,
  ];

  test('yetişkinde hiçbir yol kapalı değil', () {
    for (final r in [...parentOnly, ...byPermission.keys, ...open]) {
      expect(ChildAccessPolicy.blockOf(ChildAccess.adult, r), isNull, reason: r);
    }
  });

  test('veliye ait yollar çocukta izinler açık olsa da kapalı', () {
    for (final r in parentOnly) {
      expect(ChildAccessPolicy.blockOf(_open, r), isA<ChildParentOnly>(), reason: r);
    }
  });

  test('izinli bölüm: izin kapalıysa o izinle kapalı, açıksa açık', () {
    for (final MapEntry(key: r, value: p) in byPermission.entries) {
      expect(ChildAccessPolicy.blockOf(_open, r), isNull, reason: r);
      final block = ChildAccessPolicy.blockOf(_closed, r);
      expect(block, isA<ChildPermissionOff>().having((b) => b.permission, 'permission', p), reason: r);
      final onlyThis = ChildAccess(isChild: true, permissions: {p});
      expect(ChildAccessPolicy.blockOf(onlyThis, r), isNull, reason: '$r yalnız ${p.wire} ile');
    }
  });

  test('QR okut BUAN ya da FIRSAT ile açık (tezgâh fırsatı da QR\'la okutulur); ikisi de kapalıysa BUAN adına kapalı', () {
    expect(ChildAccessPolicy.blockOf(const ChildAccess(isChild: true, permissions: {ChildPermission.buan}), Routes.qrScan), isNull);
    expect(ChildAccessPolicy.blockOf(const ChildAccess(isChild: true, permissions: {ChildPermission.opportunity}), Routes.qrScan), isNull);
    expect(
      ChildAccessPolicy.blockOf(_closed, Routes.qrScan),
      isA<ChildPermissionOff>().having((b) => b.permission, 'permission', ChildPermission.buan),
    );
    expect(ChildAccessPolicy.blockOf(ChildAccess.adult, Routes.qrScan), isNull);
  });

  test('açık yollar çocukta izinler kapalı olsa da açık', () {
    for (final r in open) {
      expect(ChildAccessPolicy.blockOf(_closed, r), isNull, reason: r);
    }
  });

  test('özel önek genelden önce: Pazar HEDIYE, Davet veliye ait, BU\'AN BUAN', () {
    const giftOff = ChildAccess(isChild: true, permissions: {ChildPermission.buan});
    expect(ChildAccessPolicy.blockOf(giftOff, Routes.market), isA<ChildPermissionOff>());
    expect(ChildAccessPolicy.blockOf(giftOff, Routes.buan), isNull);
    expect(ChildAccessPolicy.blockOf(giftOff, Routes.invite), isA<ChildParentOnly>());
  });

  test('kısayol / kart gizleme (isHiddenRoute) aynı tabloyu kullanır', () {
    expect(isHiddenRoute(Routes.coupons, _open), isTrue);
    expect(isHiddenRoute(Routes.applications, _open), isFalse, reason: 'salt okunur liste açık');
    expect(isHiddenRoute(Routes.games, _closed), isTrue);
    expect(isHiddenRoute(Routes.games, _open), isFalse);
    expect(isHiddenRoute(Routes.applications), isFalse, reason: 'yetişkin varsayılan');
    expect(isHiddenRoute(null, _closed), isFalse);
  });

  test('kapalı ekran adresi: veliye ait sorgusuz, izin kapalı ?izin=', () {
    expect(childBlockedRoute(const ChildParentOnly()), Routes.childBlocked);
    expect(childBlockedRoute(const ChildPermissionOff(ChildPermission.opportunity)), '${Routes.childBlocked}?izin=FIRSAT');
  });

  group('router koruması', () {
    late SessionController session;
    late ChildAccessController access;

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      session = SessionController(secure: SecureStorage(), cache: await CacheStore.create());
      access = ChildAccessController(session: session, fetch: () async => const Success(_closed));
    });

    tearDown(() => access.dispose());

    Future<void> signedInChild() async {
      await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'c1', firstName: 'Ece', lastName: 'K'));
      await access.refresh();
    }

    test('çocuk: veliye ait yol → "velin yapabilir", izni kapalı → ?izin=, açık yol geçer', () async {
      await signedInChild();
      expect(access.isChild, isTrue);
      expect(guardRoute(session, Routes.payment, childAccess: access), Routes.childBlocked);
      expect(guardRoute(session, '/basvuru/p1', childAccess: access), Routes.childBlocked);
      expect(guardRoute(session, Routes.games, childAccess: access), '${Routes.childBlocked}?izin=OYUN');
      expect(guardRoute(session, Routes.buan, childAccess: access), '${Routes.childBlocked}?izin=BUAN');
      expect(guardRoute(session, Routes.home, childAccess: access), isNull);
      expect(guardRoute(session, Routes.childBlocked, childAccess: access), isNull, reason: 'kapalı ekranın kendisi döngüye girmez');
    });

    test('yetişkin ve misafir: çocuk kuralı uygulanmaz', () async {
      await session.restore(); // misafir
      expect(guardRoute(session, Routes.games, childAccess: access), isNull);
      access.dispose();
      access = ChildAccessController(session: session, fetch: () async => const Success(ChildAccess.adult));
      await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'v1', firstName: 'Ali', lastName: 'K'));
      await access.refresh();
      expect(guardRoute(session, Routes.payment, childAccess: access), isNull);
      expect(guardRoute(session, Routes.payment), isNull, reason: 'controller yoksa yetişkin');
    });
  });
}

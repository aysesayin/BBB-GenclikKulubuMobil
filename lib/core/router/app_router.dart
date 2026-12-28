import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/games/game.dart';
import '../../features/buan/buan_routes.dart';
import '../../features/buan/tasks/tasks_routes.dart';
import '../../features/buan/view/buan_view.dart';
import '../../features/card_qr/card_routes.dart';
import '../../features/card_qr/view/card_view.dart';
import '../../features/child_profile/child_access_policy.dart';
import '../../features/child_profile/child_profile_routes.dart';
import '../../features/content/content_routes.dart';
import '../../features/events/events_routes.dart';
import '../../features/firm/firm_routes.dart';
import '../../features/games/games_routes.dart';
import '../../features/home/home_routes.dart';
import '../../features/home/view/home_view.dart';
import '../../features/onboarding/onboarding_routes.dart';
import '../../features/opportunities/opportunities_routes.dart';
import '../../features/opportunities/view/opportunity_list_view.dart';
import '../../features/profile/profile_routes.dart';
import '../../features/profile/view/profile_view.dart';
import '../../features/projects/projects_routes.dart';
import '../../features/services/services_routes.dart';
import '../../features/training/training_routes.dart';
import '../network/api_endpoints.dart';
import '../session/child_access_controller.dart';
import '../session/session_controller.dart';
import 'main_shell.dart';
import 'navigator_keys.dart';
import 'not_found_view.dart';
import 'routes.dart';

/// Uygulama yönlendiricisi. Her özellik kendi `*_routes.dart` dosyasında rota
/// listesi yayınlar; burada yalnız iskelet (kabuk + sekmeler + guard) kurulur.
///
/// Sekme içi alt rotalar alt navigasyonu gösterir; tam ekran olması gereken alt
/// rotalar `parentNavigatorKey: rootNavigatorKey` kullanır.
///
/// [childAccess]: çocuk oturumunda kapalı ekran ([ChildAccessPolicy]) "kapalı" ekranına yönlenir; verilmezse (testler)
/// yetişkin.
GoRouter createRouter(SessionController session, {ChildAccessController? childAccess}) => GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: Routes.splash,
      // Platformun verdiği ilk yol (ör. dış intent'teki "route") açılışı (splash) atlatmasın; web'de adres çubuğu geçerli.
      overridePlatformDefaultLocation: !kIsWeb,
      errorBuilder: (_, _) => const NotFoundView(),
      refreshListenable: childAccess == null ? session : Listenable.merge([session, childAccess]),
      redirect: (context, state) => guardRoute(session, state.matchedLocation, uri: state.uri, childAccess: childAccess),
      routes: [
        GoRoute(path: '/', redirect: (_, _) => Routes.home),
        GoRoute(
          path: Routes.inviteDeepLink,
          redirect: (_, s) => Routes.registerWithReferral(s.pathParameters['code'] ?? ''),
        ),
        GoRoute(path: '/firsat', redirect: (_, _) => Routes.opportunities),
        ...onboardingRoutes,
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainShell(shell: shell),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.home,
                builder: (_, _) => const HomeView(),
                routes: [...eventsKesfetRoutes, ...servicesKesfetRoutes, ...gamesKesfetRoutes, ...projectsKesfetRoutes],
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.opportunities,
                builder: (_, _) => const OpportunityListView(),
                routes: opportunitiesBranchRoutes,
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.card,
                builder: (_, _) => const CardView(),
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.buan,
                builder: (_, _) => const BuanView(),
                routes: [...buanBranchRoutes, ...buanTaskBranchRoutes],
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.profile,
                builder: (_, _) => const ProfileView(),
                routes: [...profileBranchRoutes, ...servicesProfileRoutes],
              ),
            ]),
          ],
        ),
        ...homeRootRoutes,
        ...contentRootRoutes,
        ...opportunitiesRootRoutes,
        ...cardRootRoutes,
        ...eventsRootRoutes,
        ...servicesRootRoutes,
        ...trainingRootRoutes,
        ...gamesRootRoutes,
        ...firmRootRoutes,
        ...childProfileRootRoutes,
      ],
    );

/// Yönlendirici koruması ([loc]: eşleşen yol, [uri]: tam adres; misafir karşılamasının dönüş adresi).
@visibleForTesting
String? guardRoute(SessionController session, String loc, {Uri? uri, ChildAccessController? childAccess}) {
  // BU'AN listesindeki oyun görevi (`oyun-*` beyanı) "Yaptım" ile değil oyunla tamamlanır → oyuna git.
  if (gameRouteForTask(loc) case final game?) return game;
  // Tanıtım hikâyesi ve ilgi alanları canlıda da akıştadır (9 Ara 2026: mock tasarım esas). Canlıda tutar vaadi
  // olmadığından hikâye ve karşılama metinleri bonus 0 iken tutarsız biçimde çizilir.
  // Canlıda karşılığı olmayan bölüm (sekme kökü dahil) Keşfet'e döner: "Yakında" sayfası yok, sekmesi çizilmez.
  if (ApiConfig.isLive && Routes.isLiveUnavailable(loc)) return Routes.home;
  if (session.status == SessionStatus.unknown) return null; // splash oturumu çözer
  if (session.isGuest && Routes.isProtected(loc)) {
    return Uri(path: Routes.welcome, queryParameters: {'from': (uri ?? Uri.parse(loc)).toString()}).toString();
  }
  // Çocuk oturumu: veliye ait ya da izni kapalı ekran yerine kısa açıklama (menüde zaten gizli; bağlantı, bildirim).
  if (session.isAuthenticated && childAccess != null) {
    if (ChildAccessPolicy.blockOf(childAccess.access, loc) case final block?) return childBlockedRoute(block);
  }
  return null;
}

/// `/buan/gorev/oyun-<ad>` → oyunun ekranı (bilinmiyorsa Oyunlar listesi); oyun görevi değilse null.
String? gameRouteForTask(String location) {
  const prefix = '/buan/gorev/';
  if (!location.startsWith(prefix)) return null;
  final gameId = GameIds.gameIdOfTask(location.substring(prefix.length).split('/').first);
  if (gameId == null) return null;
  return GameRoutes.of(gameId) ?? Routes.games;
}

/// Rota parametresi okuma kısayolu.
extension GoRouterStateX on GoRouterState {
  String param(String name) => pathParameters[name] ?? '';
}

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/games/game.dart';
import '../../features/buan/buan_routes.dart';
import '../../features/buan/tasks/tasks_routes.dart';
import '../../features/buan/view/buan_view.dart';
import '../../features/card_qr/card_routes.dart';
import '../../features/card_qr/view/card_view.dart';
import '../../features/events/events_routes.dart';
import '../../features/games/games_routes.dart';
import '../../features/home/home_routes.dart';
import '../../features/home/view/home_view.dart';
import '../../features/onboarding/onboarding_routes.dart';
import '../../features/opportunities/opportunities_routes.dart';
import '../../features/opportunities/view/opportunity_list_view.dart';
import '../../features/profile/profile_routes.dart';
import '../../features/profile/view/profile_view.dart';
import '../../features/services/services_routes.dart';
import '../network/api_endpoints.dart';
import '../network/live_features.dart';
import '../session/session_controller.dart';
import '../widgets/coming_soon_page.dart';
import 'main_shell.dart';
import 'navigator_keys.dart';
import 'routes.dart';

/// Uygulama yönlendiricisi. Her özellik kendi `*_routes.dart` dosyasında rota
/// listesi yayınlar; burada yalnız iskelet (kabuk + sekmeler + guard) kurulur.
///
/// Sekme içi alt rotalar alt navigasyonu gösterir; tam ekran olması gereken alt
/// rotalar `parentNavigatorKey: rootNavigatorKey` kullanır.
GoRouter createRouter(SessionController session) => GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: Routes.splash,
      refreshListenable: session,
      redirect: (context, state) => _guard(session, state),
      routes: [
        GoRoute(path: '/', redirect: (_, _) => Routes.home),
        GoRoute(
          path: Routes.inviteDeepLink,
          redirect: (_, s) => Routes.registerWithReferral(s.pathParameters['code'] ?? ''),
        ),
        GoRoute(path: '/firsat', redirect: (_, _) => Routes.opportunities),
        ...onboardingRoutes,
        GoRoute(path: Routes.comingSoon, builder: (_, _) => const ComingSoonPage(pushed: true)),
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainShell(shell: shell),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.home,
                builder: (_, _) => const HomeView(),
                routes: [...eventsKesfetRoutes, ...servicesKesfetRoutes, ...gamesKesfetRoutes],
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.opportunities,
                builder: (_, _) => ApiConfig.isLive && !LiveFeatures.on(LiveDomain.opportunities) ? const ComingSoonPage() : const OpportunityListView(),
                routes: opportunitiesBranchRoutes,
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.card,
                builder: (_, _) => ApiConfig.isLive && !LiveFeatures.on(LiveDomain.card) ? const ComingSoonPage() : const CardView(),
              ),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                path: Routes.buan,
                builder: (_, _) => ApiConfig.isLive && !LiveFeatures.on(LiveDomain.buan) ? const ComingSoonPage() : const BuanView(),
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
        ...opportunitiesRootRoutes,
        ...cardRootRoutes,
        ...eventsRootRoutes,
        ...servicesRootRoutes,
        ...gamesRootRoutes,
      ],
    );

String? _guard(SessionController session, GoRouterState state) {
  final loc = state.matchedLocation;
  // BU'AN listesindeki oyun görevi (`oyun-*` beyanı) "Yaptım" ile değil oyunla tamamlanır → oyuna git.
  if (gameRouteForTask(loc) case final game?) return game;
  // Canlıda ilgi alanı ucu yok; kayıt doğrudan Bursa Hesabı'yla başlar (ilgi alanı adımı atlanır).
  if (ApiConfig.isLive && loc == Routes.interests) return Routes.register;
  // Tanıtım hikâyesi BUAN / indirim vaadi üzerine kurulu; canlıda bunlar yok → doğrudan karşılama.
  if (ApiConfig.isLive && loc == Routes.onboarding) return Routes.welcome;
  // Karşılığı olmayan bölümler: sekme kökü yerinde "Çok yakında" çizer; alt sayfalar ortak sayfaya gider.
  // Yer tutucular gizliyse (mağaza derlemesi, YAKINDA=false) bu bölümlerin hepsi Keşfet'e döner.
  if (ApiConfig.isLive && Routes.isLiveUnavailable(loc)) {
    if (ApiConfig.hideComingSoon) return Routes.home;
    if (!Routes.liveUnavailableTabs.contains(loc)) return Routes.comingSoon;
  }
  if (session.status == SessionStatus.unknown) return null; // splash oturumu çözer
  if (session.isGuest && Routes.isProtected(loc)) {
    return Uri(path: Routes.welcome, queryParameters: {'from': state.uri.toString()}).toString();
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

/// Testlerde/özelliklerde yönlendiriciye erişim.
GoRouter routerOf(BuildContext context) => GoRouter.of(context);

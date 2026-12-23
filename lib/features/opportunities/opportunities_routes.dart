import 'package:go_router/go_router.dart';

import '../../data/models/opportunities/claim.dart';

import 'view/claimed_view.dart';
import 'view/my_opportunities_view.dart';
import 'view/opportunity_detail_view.dart';

/// Fırsatlar sekmesi içindeki alt rotalar (alt navigasyon görünür): `/firsatlar/cuzdan`.
final List<RouteBase> opportunitiesBranchRoutes = [GoRoute(
    path: 'cuzdan',
    // `?durum=kullanildi`: Profil'deki "Kullandığın fırsat" sayacından, Kullanıldı sekmesi açık gelir.
    builder: (_, s) => MyOpportunitiesView(initialStatus: s.uri.queryParameters['durum'] == 'kullanildi' ? WalletStatus.used : null),
  )];

/// Tam ekran rotalar (kök navigator).
final List<RouteBase> opportunitiesRootRoutes = [
  // Slug rotası kimlik rotalarından önce: `/firsat/adres/yakalandi` gibi bir adres slug olarak okunur.
  GoRoute(
    path: '/firsat/adres/:slug',
    builder: (_, s) => OpportunityDetailView(key: s.pageKey, id: s.pathParameters['slug'] ?? '', bySlug: true),
  ),
  GoRoute(
    path: '/firsat/:id',
    builder: (_, s) => OpportunityDetailView(key: s.pageKey, id: s.pathParameters['id'] ?? ''),
  ),
  GoRoute(
    path: '/firsat/:id/yakalandi',
    builder: (_, s) => ClaimedView(key: s.pageKey, id: s.pathParameters['id'] ?? '', extra: ClaimedExtra.from(s.extra)),
  ),
];

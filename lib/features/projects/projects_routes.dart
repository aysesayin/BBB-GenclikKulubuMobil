import 'package:go_router/go_router.dart';

import 'view/project_view.dart';

/// Keşfet sekmesi içindeki proje rotaları (`/kesfet/projeler/{slug}`, alt navigasyon görünür).
final List<RouteBase> projectsKesfetRoutes = [
  GoRoute(
    path: 'projeler/:slug',
    builder: (_, state) => ProjectView(slug: state.pathParameters['slug'] ?? '', facilityId: state.uri.queryParameters['tesis']),
  ),
];

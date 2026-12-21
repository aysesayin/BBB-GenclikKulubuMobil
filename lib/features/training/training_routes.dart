import 'package:go_router/go_router.dart';

import 'branches/view/training_branch_view.dart';

/// Tam ekran rotalar.
final List<RouteBase> trainingRootRoutes = [
  GoRoute(path: '/brans/:slug', builder: (_, s) => TrainingBranchView(slug: s.pathParameters['slug'] ?? '')),
];

import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../data/models/content/site_content.dart';
import '../faq/view/faq_view.dart';
import 'view/content_page_view.dart';
import 'view/news_view.dart';

/// İçerik (CMS) tam ekran rotaları: haber/duyuru listesi, içerik sayfası, SSS. Hepsi misafire açık.
final List<RouteBase> contentRootRoutes = [
  GoRoute(
    path: Routes.news,
    builder: (_, s) => NewsView(kind: s.uri.queryParameters['tur'] == 'duyuru' ? NewsKind.announcement : NewsKind.news),
  ),
  GoRoute(path: '/icerik/:slug', builder: (_, s) => ContentPageView(slug: s.pathParameters['slug'] ?? '')),
  GoRoute(path: Routes.faq, builder: (_, s) => FaqView(focusId: s.uri.queryParameters['soru'])),
];

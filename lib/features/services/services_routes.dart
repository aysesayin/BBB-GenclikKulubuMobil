import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../data/models/services/application.dart';
import '../../data/models/services/payment.dart';
import 'applications/view/application_detail_view.dart';
import 'applications/view/applications_view.dart';
import 'applications/view_model/applications_view_model.dart';
import 'apply/view/application_form_view.dart';
import 'apply/view_model/application_form_view_model.dart';
import 'cart/view/cart_view.dart';
import 'payment/view/payment_view.dart';
import 'pool/view/pools_view.dart';
import 'session/view/session_view.dart';
import 'sports_school/view/sports_school_view.dart';
import 'tennis/view/tennis_view.dart';

/// Keşfet sekmesi içindeki alt rotalar (alt navigasyon görünür).
final List<RouteBase> servicesKesfetRoutes = [
  GoRoute(path: 'havuzlar', builder: (_, _) => const PoolsView()),
  // `?sekme=tenis` ([Routes.tennis]): Spor Okulları yerine Tenis sayfası (ana sayfadaki Tenis kısayolu).
  GoRoute(
    path: 'spor-okullari',
    builder: (_, s) => s.uri.queryParameters['sekme'] == 'tenis' ? const TennisView() : const SportsSchoolView(),
  ),
];

/// Profil sekmesi içindeki alt rotalar.
final List<RouteBase> servicesProfileRoutes = [
  GoRoute(
    path: 'basvurularim',
    // `?durum=` sitedeki gibi açılacak sekme (iptal / iade bildirimi → Geçmiş).
    builder: (_, s) => ApplicationsView(initialTab: ApplicationsTab.fromQuery(s.uri.queryParameters['durum'])),
    routes: [
      // Kayıt listeden taşınır; dışarıdan gelen bağlantı listeye döner.
      GoRoute(
        path: ':id',
        redirect: (_, s) => s.extra is Application ? null : Routes.applications,
        builder: (_, s) => ApplicationDetailView(app: s.extra! as Application),
      ),
    ],
  ),
];

/// Tam ekran rotalar.
final List<RouteBase> servicesRootRoutes = [
  GoRoute(
    path: '/seans/:itemId',
    builder: (_, s) => SessionView(itemId: s.pathParameters['itemId'] ?? ''),
  ),
  GoRoute(path: Routes.purchase, builder: (_, _) => const CartView()),
  // Yalnız uygulama içinden açılır ([ScreenPaymentLauncher]); dışarıdan gelen bağlantı Başvurularım'a döner.
  GoRoute(
    path: Routes.payment,
    redirect: (_, s) => s.extra is PaymentRequest ? null : Routes.applications,
    builder: (_, s) => PaymentView(request: s.extra! as PaymentRequest),
  ),
  // Kişi ve seans program sayfasında seçilir: seçimsiz (bağlantıyla) gelen program sayfasına gider.
  GoRoute(
    path: '/basvuru/:programId',
    redirect: (_, s) {
      final id = s.pathParameters['programId'] ?? '';
      final extra = s.extra;
      return extra is ApplicationFormArgs && extra.programId == id ? null : Routes.event(id);
    },
    builder: (_, s) => ApplicationFormView(args: s.extra! as ApplicationFormArgs),
  ),
];

import 'package:go_router/go_router.dart';

import '../../core/router/navigator_keys.dart';
import '../../data/models/profile/delete_request.dart';
import '../training/dues/view/dues_view.dart';
import 'children/view/child_detail_view.dart';
import 'children/view/children_view.dart';
import 'consents/view/consents_view.dart';
import 'coupons/view/coupons_view.dart';
import 'delete_requested/view/delete_requested_view.dart';
import 'discounts/view/discounts_view.dart';
import 'documents/view/documents_view.dart';
import 'exam_results/view/exam_result_detail_view.dart';
import 'exam_results/view/exam_results_view.dart';
import 'favorites/view/favorites_view.dart';
import 'interests/view/my_interests_view.dart';
import 'point_movements/view/point_movements_view.dart';
import 'points/view/points_view.dart';
import 'qualifications/view/qualifications_view.dart';
import 'ratings/view/ratings_view.dart';
import 'report_card/view/report_card_view.dart';
import 'sessions/view/sessions_view.dart';
import 'settings/view/settings_view.dart';
import 'support/view/support_view.dart';
import 'support/view/ticket_detail_view.dart';
import 'surveys/view/survey_form_view.dart';
import 'surveys/view/surveys_view.dart';

/// Profil sekmesinin alt rotaları. Kuponlar sekme içinde (alt navigasyon görünür),
/// diğerleri kök navigator'da tam ekran açılır.
final List<RouteBase> profileBranchRoutes = [
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'ayarlar', builder: (_, _) => const SettingsView()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'indirim', builder: (_, _) => const DiscountsView()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'cocuk',
    // `?bildirim=1` (COCUK_* bildirimi): tek çocuk varsa onun ekranı açılır.
    builder: (_, state) => ChildrenView(openSingle: state.uri.queryParameters['bildirim'] == '1'),
    routes: [
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: ':id',
        builder: (_, state) => ChildDetailView(
          childId: state.pathParameters['id'] ?? '',
          args: state.extra is ChildDetailArgs ? state.extra! as ChildDetailArgs : const ChildDetailArgs(),
        ),
      ),
    ],
  ),
  GoRoute(path: 'kuponlar', builder: (_, _) => const CouponsView()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'belgelerim',
    builder: (_, state) => DocumentsView(ownerId: state.uri.queryParameters['kisi'], type: state.uri.queryParameters['tur']),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'puanlarim', builder: (_, _) => const PointsView()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'puan-hareketleri', builder: (_, _) => const PointMovementsView()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'oturumlar', builder: (_, _) => const SessionsView()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'degerlendirmelerim', builder: (_, _) => const RatingsView()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'karnem', builder: (_, _) => const ReportCardView()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'sinav-sonuclarim',
    builder: (_, _) => const ExamResultsView(),
    routes: [
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: ':id',
        builder: (_, state) => ExamResultDetailView(id: state.pathParameters['id'] ?? ''),
      ),
    ],
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'ilgi-alanlarim', builder: (_, _) => const MyInterestsView()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'favorilerim',
    builder: (_, state) => FavoritesView(tab: state.uri.queryParameters['tur']),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'aidatlarim', builder: (_, _) => const DuesView()),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'niteliklerim', builder: (_, _) => const QualificationsView()),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'onaylarim',
    builder: (_, state) => ConsentsView(
      popWhenDone: state.uri.queryParameters['donus'] == '1',
      programId: state.uri.queryParameters['program'],
      institutionId: state.uri.queryParameters['kurum'],
    ),
  ),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'destek',
    builder: (_, state) => SupportView(legal: state.uri.queryParameters['bolum'] == 'yasal'),
  ),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'destek/:id',
    builder: (_, state) => TicketDetailView(id: state.pathParameters['id'] ?? ''),
  ),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'anketler',
    builder: (_, _) => const SurveysView(),
    routes: [
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: ':id',
        builder: (_, state) => SurveyFormView(id: state.pathParameters['id']!),
      ),
    ],
  ),
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'hesap-silme-talebi',
    builder: (_, state) => DeleteRequestedView(receipt: state.extra as DeleteRequestReceipt?),
  ),
];

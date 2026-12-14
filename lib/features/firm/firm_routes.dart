import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import 'view/firm_invite_view.dart';
import 'view/firm_panel_view.dart';
import 'view/firm_qr_view.dart';

/// Firma paneli rotaları (kök navigator, tam ekran). Davet kodu uygulama içinde `?k=`, sitenin bağlantısında `#k=`.
final List<RouteBase> firmRootRoutes = [
  GoRoute(
    path: Routes.firmPanel,
    builder: (_, s) => FirmPanelView(key: s.pageKey, firmId: s.uri.queryParameters['id']),
  ),
  GoRoute(
    path: Routes.firmInvite,
    builder: (_, s) => FirmInviteView(key: s.pageKey, code: _inviteCode(s.uri)),
  ),
  GoRoute(
    path: '/firma/:firmId/qr/:offerId',
    builder: (_, s) => FirmQrView(
      key: s.pageKey,
      firmId: s.pathParameters['firmId'] ?? '',
      offerId: s.pathParameters['offerId'] ?? '',
      title: s.extra is String ? s.extra! as String : null,
    ),
  ),
];

String? _inviteCode(Uri uri) {
  if (uri.queryParameters['k'] case final k? when k.isNotEmpty) return k;
  if (uri.fragment.isEmpty) return null;
  try {
    return Uri.splitQueryString(uri.fragment)['k'];
  } on FormatException {
    return null;
  }
}

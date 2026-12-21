import 'package:go_router/go_router.dart';

import '../../core/router/navigator_keys.dart';
import '../../core/router/routes.dart';
import '../../data/models/profile/child_access.dart';
import 'child_access_policy.dart';
import 'link/view/child_device_link_view.dart';
import 'link/view/child_setup_view.dart';
import 'link/view_model/child_device_link_view_model.dart';
import 'view/child_blocked_view.dart';
import 'view/child_sign_out_view.dart';

/// Çocuk profili rotaları (tam ekran). B3'ün "Çocuk profili kur" ekranı buraya eklenir.
final List<RouteBase> childProfileRootRoutes = [
  // B2: veli bağlamış çocuğun çıkışı (PIN ya da "Velimden iste"); `ChildSignOutFlow` açar.
  GoRoute(path: Routes.childSignOut, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const ChildSignOutView()),
  GoRoute(
    path: Routes.childBlocked,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => ChildBlockedView(permission: ChildPermission.parse(s.uri.queryParameters['izin'])),
  ),
  // B3: çocuğun cihazı "Çocuk profili kur" (giriş ekranından; korumalı değil).
  GoRoute(path: Routes.childSetup, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const ChildSetupView()),
  // B3: veli "Cihaz bağla" (kod + QR) ya da `?mod=ata` "Bu cihazı çocuğa ata".
  GoRoute(
    path: Routes.childDeviceLinkPattern,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => ChildDeviceLinkView(
      childId: s.pathParameters['id'] ?? '',
      mode: s.uri.queryParameters['mod'] == 'ata' ? ChildDeviceLinkMode.assign : ChildDeviceLinkMode.code,
      childName: s.uri.queryParameters['ad'],
    ),
  ),
];

/// [block] için "kapalı" ekranının adresi: veliye ait → `?izin` yok; bölüm kapalı → `?izin=OYUN`.
String childBlockedRoute(ChildBlock block) => switch (block) {
  ChildParentOnly() => Routes.childBlocked,
  ChildPermissionOff(:final permission) => Uri(path: Routes.childBlocked, queryParameters: {'izin': permission.wire}).toString(),
};

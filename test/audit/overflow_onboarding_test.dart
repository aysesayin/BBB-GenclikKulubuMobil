// Taşma denetimi · A Giriş akışı. Çalıştırma: flutter test test/audit --dart-define=TASMA_DENETIMI=true
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

const _routes = <AuditRoute>[
  AuditRoute(Routes.splash),
  AuditRoute(Routes.onboarding),
  AuditRoute(Routes.welcome),
  AuditRoute(Routes.interests),
  AuditRoute(Routes.register),
  AuditRoute(Routes.login),
  AuditRoute(Routes.summit),
  AuditRoute(Routes.prePermission),
  AuditRoute(Routes.permissions),
  AuditRoute(Routes.firstDay),
  AuditRoute(Routes.comingSoon),
];

void main() {
  setUpAll(() async {
    if (auditEnabled) await setUpAudit();
  });
  for (final r in _routes) {
    testWidgets('taşma ${r.path}', (t) => auditRoute(t, r), skip: !auditEnabled, timeout: const Timeout(Duration(minutes: 5)));
  }
}

// Taşma denetimi · I Profil. Çalıştırma: flutter test test/audit --dart-define=TASMA_DENETIMI=true
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

final _routes = <AuditRoute>[
  const AuditRoute(Routes.profile),
  const AuditRoute(Routes.settings),
  const AuditRoute(Routes.discounts),
  const AuditRoute(Routes.children),
  const AuditRoute(Routes.documents),
  const AuditRoute(Routes.coupons),
  const AuditRoute(Routes.support),
  AuditRoute(Routes.supportTicket('tck-24817')),
  AuditRoute(Routes.supportTicket('tck-24902')),
  const AuditRoute(Routes.surveys),
  AuditRoute(Routes.survey('srv-doga-yuruyusu')),
  AuditRoute(Routes.survey('srv-yuzme-kursu')),
  const AuditRoute(Routes.deleteRequested),
  const AuditRoute(Routes.applications),
  const AuditRoute(Routes.myInterests),
  const AuditRoute(Routes.supportLegal),
];

void main() {
  setUpAll(() async {
    if (auditEnabled) await setUpAudit();
  });
  for (final r in _routes) {
    testWidgets('taşma ${r.path}', (t) => auditRoute(t, r), skip: !auditEnabled, timeout: const Timeout(Duration(minutes: 5)));
  }
}

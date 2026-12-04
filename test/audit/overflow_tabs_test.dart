// Taşma denetimi · Sekmeler, B Keşfet, C Fırsatlar, D Kartım. Çalıştırma: flutter test test/audit --dart-define=TASMA_DENETIMI=true
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

final _routes = <AuditRoute>[
  const AuditRoute(Routes.home),
  const AuditRoute(Routes.search),
  const AuditRoute(Routes.notifications),
  AuditRoute(Routes.story('sto-genclik-kampi')),
  const AuditRoute(Routes.opportunities),
  const AuditRoute(Routes.myOpportunities),
  for (final id in ['opp-burulas', 'opp-dilokulu', 'opp-extrempark', 'opp-kafe', 'opp-kitapduragi', 'opp-teleferik'])
    AuditRoute(Routes.opportunity(id)),
  AuditRoute(Routes.opportunityClaimed('opp-teleferik')),
  const AuditRoute(Routes.card),
  const AuditRoute(Routes.turnstile),
  const AuditRoute(Routes.qrScan),
];

void main() {
  setUpAll(() async {
    if (auditEnabled) await setUpAudit();
  });
  for (final r in _routes) {
    testWidgets('taşma ${r.path}', (t) => auditRoute(t, r), skip: !auditEnabled, timeout: const Timeout(Duration(minutes: 5)));
  }
}

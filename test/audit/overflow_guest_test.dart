// Taşma denetimi · misafir (oturum yok) görünümleri. Çalıştırma: flutter test test/audit --dart-define=TASMA_DENETIMI=true
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

final _routes = <AuditRoute>[
  const AuditRoute(Routes.home),
  const AuditRoute(Routes.opportunities),
  const AuditRoute(Routes.card),
  const AuditRoute(Routes.buan),
  const AuditRoute(Routes.profile),
  const AuditRoute(Routes.welcome),
  AuditRoute(Routes.opportunity('opp-teleferik')),
  AuditRoute(Routes.event('evt-genclik-kampi')),
  AuditRoute(Routes.reward('rwd-teleferik')),
  AuditRoute(Routes.place('plc-fethiye-spor')),
];

void main() {
  setUpAll(() async {
    if (auditEnabled) await setUpAudit(signedIn: false);
  });
  for (final r in _routes) {
    testWidgets('taşma misafir ${r.path}', (t) => auditRoute(t, r), skip: !auditEnabled, timeout: const Timeout(Duration(minutes: 5)));
  }
}

// Taşma denetimi · E BUAN ve görevler. Çalıştırma: flutter test test/audit --dart-define=TASMA_DENETIMI=true
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

final _routes = <AuditRoute>[
  const AuditRoute(Routes.buan),
  const AuditRoute(Routes.market),
  for (final id in [
    'rwd-giyim',
    'rwd-ingilizce',
    'rwd-kapadokya',
    'rwd-kitap',
    'rwd-market',
    'rwd-ogle-yemegi',
    'rwd-oyun-kodu',
    'rwd-teleferik',
    'rwd-yks',
  ])
    AuditRoute(Routes.reward(id)),
  const AuditRoute(Routes.league),
  const AuditRoute(Routes.badges),
  const AuditRoute(Routes.history),
  const AuditRoute(Routes.dailySpin),
  const AuditRoute(Routes.watchEarn),
  const AuditRoute(Routes.steps),
  const AuditRoute(Routes.quiz),
  const AuditRoute(Routes.invite),
  const AuditRoute(Routes.photoReport),
  for (final id in [
    'tsk-biko-is',
    'tsk-biko-staj',
    'tsk-follow',
    'tsk-idea',
    'tsk-invite',
    'tsk-photo',
    'tsk-qr',
    'tsk-volunteer',
  ])
    AuditRoute(Routes.task(id)),
];

void main() {
  setUpAll(() async {
    if (auditEnabled) await setUpAudit();
  });
  for (final r in _routes) {
    testWidgets('taşma ${r.path}', (t) => auditRoute(t, r), skip: !auditEnabled, timeout: const Timeout(Duration(minutes: 5)));
  }
}

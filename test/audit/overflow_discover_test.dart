// Taşma denetimi · F Oyunlar, G Etkinlik & Keşif, H Hizmetler. Çalıştırma: flutter test test/audit --dart-define=TASMA_DENETIMI=true
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'overflow_harness.dart';

final _routes = <AuditRoute>[
  const AuditRoute(Routes.games),
  const AuditRoute(Routes.events),
  for (final id in ['evt-arduino-robot', 'evt-genclik-kampi', 'evt-kariyer-cv', 'evt-uludag-yuruyus', 'evt-zumba'])
    AuditRoute(Routes.event(id)),
  const AuditRoute(Routes.map),
  for (final id in ['plc-asik-veysel-gm', 'plc-fethiye-spor', 'plc-millet-gsm', 'plc-sehir-tiyatrosu']) AuditRoute(Routes.place(id)),
  const AuditRoute(Routes.pools),
  const AuditRoute(Routes.sportsSchools),
  for (final id in ['itm-fethiye-gunluk', 'itm-mihrapli-kurs']) ...[
    AuditRoute(Routes.sessions(id)),
    AuditRoute(Routes.apply(id)),
  ],
  const AuditRoute(Routes.purchase),
];

void main() {
  setUpAll(() async {
    if (auditEnabled) await setUpAudit();
  });
  for (final r in _routes) {
    testWidgets('taşma ${r.path}', (t) => auditRoute(t, r), skip: !auditEnabled, timeout: const Timeout(Duration(minutes: 5)));
  }
}

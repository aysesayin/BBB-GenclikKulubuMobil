import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/points/buan_pending_notice.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/points/buan_points_store.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light,
  locale: const Locale('tr'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: child)),
);

const _items = [
  BuanPendingItem(title: 'Gençlik Anketi', amount: 500),
  BuanPendingItem(title: 'Adım At', amount: 750),
  BuanPendingItem(title: 'Fikrin ile Kazan', amount: 150, needsApproval: true),
  BuanPendingItem(title: 'Günlük Şans', amount: 50),
  BuanPendingItem(title: 'Davet Et', amount: 200),
];

/// Yolda puan uyarısı: toplam, 24 saat notu ve hangi puanların yüklenmediği.
void main() {
  testWidgets('hangi puanların yüklenmediğini yazar; üçten fazlası "ve N görev daha"', (tester) async {
    await tester.pumpWidget(_app(const BuanPendingNotice(amount: 1650, items: _items)));

    expect(find.text("1.650 BU'AN yolda"), findsOneWidget);
    expect(find.textContaining('24 saat içinde hesabına yüklenecek'), findsOneWidget);
    expect(find.text('Gençlik Anketi'), findsOneWidget);
    expect(find.text('+500'), findsOneWidget);
    expect(find.text('Adım At'), findsOneWidget);
    expect(find.text('Fikrin ile Kazan'), findsOneWidget);
    expect(find.text('Onay bekliyor'), findsOneWidget);
    expect(find.text('Yükleniyor'), findsNWidgets(2));
    expect(find.text('Günlük Şans'), findsNothing);
    expect(find.text('ve 2 görev daha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ana sayfa şeridi tek satır: liste yok', (tester) async {
    await tester.pumpWidget(_app(const BuanPendingNotice(amount: 1650, items: _items, compact: true)));

    expect(find.text("1.650 BU'AN 24 saat içinde hesabına yüklenecek"), findsOneWidget);
    expect(find.text('Gençlik Anketi'), findsNothing);
  });

  testWidgets('yolda puan yoksa çizilmez', (tester) async {
    await tester.pumpWidget(_app(const BuanPendingNotice(amount: 0, items: _items)));

    expect(find.textContaining('yolda'), findsNothing);
  });

  testWidgets('ekran okuyucu ayrıntıyı da okur', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const BuanPendingNotice(amount: 500, items: [BuanPendingItem(title: 'Gençlik Anketi', amount: 500)])));

    expect(find.bySemanticsLabel(RegExp(r'Gençlik Anketi, \+500 BUAN?, Yükleniyor')), findsOneWidget);
    handle.dispose();
  });
}

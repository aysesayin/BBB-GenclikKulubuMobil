import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/utils/geo.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/scan_result_sheet.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QR Okut hata sayfası: konum alınamadıysa nedeni söyler ve ayar / tekrar dene yolunu gösterir.
void main() {
  const geoError = ValidationException(code: GeoPoint.requiredCode);

  Future<List<String>> pump(WidgetTester tester, AppException error, {GeoIssue? issue, VoidCallback? onSettings, VoidCallback? onRetry}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ScanFailureContent(error: error, geoIssue: issue, onRetry: onRetry ?? () {}, onScanAgain: () {}, onSettings: onSettings),
          ),
        ),
      ),
    );
    await tester.pump();
    // Düğme etiketleri ekrandaki sırayla.
    final labels = ['Ayarları aç', 'Tekrar dene', 'Yeniden okut'].where((t) => find.text(t).evaluate().isNotEmpty).toList();
    labels.sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
    return labels;
  }

  testWidgets('izin kalıcı kapalı: mesaj + önce "Ayarları aç", sonra tekrar dene ve yeniden okut', (tester) async {
    var settings = 0;
    final labels = await pump(tester, geoError, issue: GeoIssue.deniedForever, onSettings: () => settings++);
    expect(find.text('Konum izni kapalı. Ayarlardan bu uygulamaya konum izni ver, sonra tekrar dene.'), findsOneWidget);
    expect(labels, ['Ayarları aç', 'Tekrar dene', 'Yeniden okut']);
    await tester.tap(find.text('Ayarları aç'));
    expect(settings, 1);
  });

  testWidgets('konum servisi kapalı: ayarlara götürür', (tester) async {
    final labels = await pump(tester, geoError, issue: GeoIssue.serviceOff, onSettings: () {});
    expect(find.text('Telefonunun konum servisi kapalı. Konumu açıp tekrar dene.'), findsOneWidget);
    expect(labels.first, 'Ayarları aç');
  });

  testWidgets('konum alınamadı / izin şimdi reddedildi: ayar yok, tekrar dene öne çıkar', (tester) async {
    var retried = 0;
    final labels = await pump(tester, geoError, issue: GeoIssue.timeout, onSettings: () {}, onRetry: () => retried++);
    expect(find.text('Konumunu alamadık. Kapıya ya da pencereye yakın bir yerde tekrar dene.'), findsOneWidget);
    expect(labels, ['Tekrar dene', 'Yeniden okut']);
    await tester.tap(find.text('Tekrar dene'));
    expect(retried, 1);

    expect(await pump(tester, geoError, issue: GeoIssue.denied, onSettings: () {}), ['Tekrar dene', 'Yeniden okut']);
    expect(find.textContaining('Konum iznini verip tekrar dene'), findsOneWidget);
  });

  testWidgets('konumla ilgisiz hata: yalnız yeniden okut', (tester) async {
    final labels = await pump(tester, const ConflictException(serverMessage: 'Bugün bu merkeze zaten geldin'));
    expect(find.text('Bugün bu merkeze zaten geldin'), findsOneWidget);
    expect(labels, ['Yeniden okut']);
  });
}

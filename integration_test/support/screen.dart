// Ekran yardımcıları: metinle arama, kaydırarak bulma, tanılama dökümü.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../app_e2e.dart';

/// Ekrandaki metinlerin (Text / RichText) listesi; hata iletisine ve `E2E_DOKUM` tanılamasına.
List<String> visibleTexts(WidgetTester tester) {
  final out = <String>{};
  for (final e in find.byType(RichText).evaluate()) {
    final t = (e.widget as RichText).text.toPlainText().trim();
    if (t.isNotEmpty && t.length < 120) out.add(t.replaceAll('\n', ' '));
  }
  return out.toList();
}

/// `--dart-define=E2E_DOKUM=true`: her adımda ekrandaki metinler konsola yazılır (seçici yazarken).
const _dump = bool.fromEnvironment('E2E_DOKUM');

void dumpScreen(WidgetTester tester, String label) {
  if (!_dump) return;
  // ignore: avoid_print
  print('E2E_DOKUM [$label] ${visibleTexts(tester).join(' | ')}');
}

/// [finder] görünene kadar bekler; görünmezse ekrandaki metinlerle birlikte düşer.
Future<void> expectVisible(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20), String? reason}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('${reason ?? 'Beklenen öğe görünmedi'}: $finder\nEkrandaki metinler: ${visibleTexts(tester).join(' | ')}');
}

/// [finder] kaybolana kadar bekler (ekran kapandı, yönlendirme bitti).
Future<void> expectGone(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isEmpty) return;
  }
  fail('Öğe ${timeout.inSeconds} sn içinde kaybolmadı: $finder\nEkrandaki metinler: ${visibleTexts(tester).join(' | ')}');
}

/// İlk kaydırılabilir alanı [finder] görünene kadar kaydırır (tembel listeler).
Future<void> scrollTo(WidgetTester tester, Finder finder, {Finder? scrollable, double delta = 300, int maxScrolls = 40, String? reason}) async {
  final target = scrollable ?? find.byType(Scrollable).first;
  for (var i = 0; i < maxScrolls && finder.evaluate().isEmpty; i++) {
    await tester.drag(target, Offset(0, -delta), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 250));
  }
  await expectVisible(tester, finder, timeout: const Duration(seconds: 2), reason: reason);
}

/// Dokunur ve kısa süre kare ilerletir.
Future<void> tapAndSettle(WidgetTester tester, Finder finder, {Duration settleFor = const Duration(seconds: 2)}) async {
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder.first, warnIfMissed: false);
  await settle(tester, max: settleFor);
}

/// Uygulama içi adrese gider (bildirim / bağlantıyla doğrudan açılış gibi; yönlendirici koruması uygulanır).
Future<void> goTo(WidgetTester tester, String location, {Duration settleFor = const Duration(seconds: 3)}) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
  await settle(tester, max: settleFor);
}

/// Şu anki yönlendirici adresi (yol + sorgu).
String currentLocation(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first)).routerDelegate.currentConfiguration.uri.toString();

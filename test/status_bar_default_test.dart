// Durum çubuğu simgeleri: koyu başlıklı sayfadan çıkınca temanın rengine döner.
import 'package:bbb_genclik_kulubu_app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('sayfa kendi değerini verir, çıkınca temaya döner (${brightness.name})', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          theme: ThemeData(brightness: brightness),
          builder: (_, child) => StatusBarDefault(child: child!),
          home: const Scaffold(),
        ),
      );
      final own = brightness == Brightness.dark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light;
      final base = brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, base.statusBarIconBrightness);
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => AnnotatedRegion<SystemUiOverlayStyle>(value: own, child: const Scaffold()),
        ),
      );
      await tester.pumpAndSettle();
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, own.statusBarIconBrightness);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, base.statusBarIconBrightness);
    });
  }
}

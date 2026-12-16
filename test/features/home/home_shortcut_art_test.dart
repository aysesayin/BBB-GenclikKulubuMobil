import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_shortcut_art.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keşfet kısayollarının renkli çizimleri: uygulamanın ve deneme verisinin her kısayolu çizim alır; her çizim çözülür.
void main() {
  test('canlıdaki 8 kısayolun hepsinin çizimi var', () {
    for (final s in LiveHomeService.shortcuts()) {
      expect(HomeShortcutArt.of(s.icon), isNotNull, reason: s.id);
    }
  });

  test('deneme verisindeki kısayolların hepsinin çizimi var', () {
    final json = jsonDecode(File('assets/mock/home.json').readAsStringSync()) as Map<String, dynamic>;
    final data = json['data'] as Map<String, dynamic>? ?? json;
    final shortcuts = (data['shortcuts'] as List).cast<Map<String, dynamic>>();
    expect(shortcuts, isNotEmpty);
    for (final s in shortcuts) {
      expect(HomeShortcutArt.of(s['icon'] as String), isNotNull, reason: s['id'] as String);
    }
  });

  test('bilinmeyen ikon çizim almaz (eski karoyla çizilir)', () {
    expect(HomeShortcutArt.of('tent'), isNull);
  });

  testWidgets('her çizim hatasız çözülür ve kare', (tester) async {
    await tester.runAsync(() async {
      for (final key in HomeShortcutArt.keys) {
        final info = await vg.loadPicture(SvgStringLoader(HomeShortcutArt.of(key)!), null);
        expect(info.size.width, greaterThan(0), reason: key);
        expect(info.size.width, info.size.height, reason: key);
        info.picture.dispose();
      }
    });
  });
}

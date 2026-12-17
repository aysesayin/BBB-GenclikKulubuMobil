import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/celebration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kutlama katmanının titreşimi: varsayılanda patlarken bir kez orta titreşim; `haptic: false` verilince hiç
/// (oyunlar kazanma titreşimini kendileri verir, bir kazanç iki kez titremesin).
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Stack(children: [Positioned.fill(child: child)])),
  );

  late List<Object?> haptics;

  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

  testWidgets('varsayılan: açılışta oynayınca bir kez orta titreşim', (t) async {
    await t.pumpWidget(app(const CelebrationOverlay(play: true)));
    await t.pump();
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
    await t.pumpWidget(app(const SizedBox()));
  });

  testWidgets('haptic: false → açılışta oynasa da titremez', (t) async {
    await t.pumpWidget(app(const CelebrationOverlay(play: true, haptic: false)));
    await t.pump();
    expect(haptics, isEmpty);
    await t.pumpWidget(app(const SizedBox()));
  });

  testWidgets('haptic: false → play sonradan true olunca da titremez; varsayılanda titrer', (t) async {
    await t.pumpWidget(app(const CelebrationOverlay(play: false, haptic: false)));
    await t.pumpWidget(app(const CelebrationOverlay(play: true, haptic: false)));
    await t.pump();
    expect(haptics, isEmpty);

    await t.pumpWidget(app(const CelebrationOverlay(key: ValueKey('v'), play: false)));
    await t.pumpWidget(app(const CelebrationOverlay(key: ValueKey('v'), play: true)));
    await t.pump();
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
    await t.pumpWidget(app(const SizedBox()));
  });
}

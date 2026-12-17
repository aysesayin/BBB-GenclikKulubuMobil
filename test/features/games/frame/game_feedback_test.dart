import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void fireAll() {
    GameFeedback.tap();
    GameFeedback.select();
    GameFeedback.correct();
    GameFeedback.wrong();
    GameFeedback.win();
  }

  testWidgets('widget testinde (kanal yanıt vermez) beklemeden geçer', (t) async {
    fireAll();
    await t.pump();
    expect(t.takeException(), isNull);
  });

  group('platform hata verirse', () {
    final calls = <String>[];

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add('${call.method} ${call.arguments ?? ''}'.trim());
        throw PlatformException(code: 'titresim-yok');
      });
    });

    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    test('hata yutulur; her olay kendi titreşimini ister', () async {
      fireAll();
      await pumpEventQueue();
      expect(calls, [
        'HapticFeedback.vibrate HapticFeedbackType.lightImpact',
        'HapticFeedback.vibrate HapticFeedbackType.selectionClick',
        'HapticFeedback.vibrate HapticFeedbackType.mediumImpact',
        'HapticFeedback.vibrate',
        'HapticFeedback.vibrate HapticFeedbackType.heavyImpact',
      ]);
    });
  });
}

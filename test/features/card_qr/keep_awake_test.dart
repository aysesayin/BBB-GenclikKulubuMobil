import 'package:bbb_genclik_kulubu_app/features/card_qr/utils/brightness_boost.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/utils/keep_awake.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBoost extends BrightnessBoost {
  var on = false;

  @override
  Future<bool> enable() async => on = true;

  @override
  Future<void> restore() async => on = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(KeepAwake.channel, null));

  test('açınca parlaklık ve uyku kilidi; kapatınca ikisi de bırakılır', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(KeepAwake.channel, (call) async {
      calls.add(call);
      return null;
    });
    final boost = _FakeBoost();
    final awake = KeepAwake(boost: boost);

    expect(await awake.enable(), isTrue);
    expect(boost.on, isTrue);
    await awake.disable();
    expect(boost.on, isFalse);
    await awake.disable(); // açık değilken ikinci kapatma kanala gitmez
    expect(calls.map((c) => (c.method, c.arguments)), [('set', true), ('set', false)]);
  });

  test('kanal yoksa (test / masaüstü) ya da hata verirse sessizce geçilir', () async {
    final awake = KeepAwake(boost: _FakeBoost());
    expect(await awake.enable(), isTrue);
    await awake.disable();

    messenger.setMockMethodCallHandler(KeepAwake.channel, (_) async => throw PlatformException(code: 'x'));
    expect(await awake.enable(), isTrue);
    await awake.disable();
  });
}

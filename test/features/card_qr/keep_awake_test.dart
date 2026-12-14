import 'dart:async';

import 'package:bbb_genclik_kulubu_app/features/card_qr/utils/brightness_boost.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/utils/keep_awake.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBoost extends BrightnessBoost {
  var on = false;

  /// Doluysa açma bu kapı açılana kadar bekler (yarış testi).
  Completer<void>? gate;

  @override
  Future<bool> enable() async {
    await gate?.future;
    return on = true;
  }

  @override
  Future<void> restore() async => on = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<(String, Object?)> calls;
  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(KeepAwake.channel, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(KeepAwake.channel, null));

  test('açınca parlaklık ve uyku kilidi; kapatınca ikisi de bırakılır', () async {
    final boost = _FakeBoost();
    final awake = KeepAwake(controller: KeepAwakeController(boost: boost));

    expect(await awake.enable(), isTrue);
    expect(boost.on, isTrue);
    await awake.disable();
    expect(boost.on, isFalse);
    await awake.disable(); // açık değilken ikinci kapatma kanala gitmez
    expect(calls, [('set', true), ('set', false)]);
  });

  test('kanal yoksa (test / masaüstü) ya da hata verirse sessizce geçilir', () async {
    messenger.setMockMethodCallHandler(KeepAwake.channel, null);
    final awake = KeepAwake(controller: KeepAwakeController(boost: _FakeBoost()));
    expect(await awake.enable(), isTrue);
    await awake.disable();

    messenger.setMockMethodCallHandler(KeepAwake.channel, (_) async => throw PlatformException(code: 'x'));
    expect(await awake.enable(), isTrue);
    await awake.disable();
  });

  test('ortak sayaç: bir sahip bırakınca diğerininki sönmez (Kartım sekmesi + turnike)', () async {
    final boost = _FakeBoost();
    final c = KeepAwakeController(boost: boost);
    final card = KeepAwake(controller: c);
    final turnstile = KeepAwake(controller: c);

    await card.enable();
    await turnstile.enable();
    await card.disable(); // turnike açılınca Kartım sekmesi gizlenir
    expect(boost.on, isTrue);
    expect(c.holders, 1);

    await turnstile.disable();
    expect(boost.on, isFalse);
    expect(calls, [('set', true), ('set', false)]);
  });

  test('aynı sahibin iki açması tek pay sayılır; tek kapatma bırakır', () async {
    final boost = _FakeBoost();
    final c = KeepAwakeController(boost: boost);
    final awake = KeepAwake(controller: c);

    await awake.enable();
    await awake.enable();
    expect(c.holders, 1);
    await awake.disable();
    expect(c.holders, 0);
    expect(boost.on, isFalse);
    expect(calls, [('set', true), ('set', false)]);
  });

  test('açma sürerken gelen kapatma kazanır: ekran açık kalmaz', () async {
    final boost = _FakeBoost()..gate = Completer<void>();
    final awake = KeepAwake(controller: KeepAwakeController(boost: boost));

    final enabling = awake.enable();
    await Future<void>.delayed(Duration.zero); // açma parlaklık eklentisini bekliyor
    final disabling = awake.disable();
    boost.gate!.complete();
    expect(await enabling, isFalse); // sahip bıraktı: "Parlaklık %100" çipi yanmaz
    await disabling;

    expect(boost.on, isFalse);
    expect(calls, [('set', true), ('set', false)]);

    // Sonraki açma/kapatma hâlâ çalışır (kapatma etkisiz kalmaz).
    expect(await awake.enable(), isTrue);
    await awake.disable();
    expect(boost.on, isFalse);
    expect(calls.last, ('set', false));
  });
}

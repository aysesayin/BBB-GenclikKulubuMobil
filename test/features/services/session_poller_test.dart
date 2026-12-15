import 'package:bbb_genclik_kulubu_app/features/services/session/view_model/session_poller.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var now = DateTime(2026, 10, 16, 12);
  var ticks = 0;
  SessionPoller make({Duration every = const Duration(hours: 1)}) => SessionPoller(every: every, now: () => now, onTick: () => ticks++);

  /// Platformun yaşam döngüsü iletisi (binding ara durumları kendisi üretir).
  Future<void> lifecycle(AppLifecycleState s) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.lifecycle.name,
    SystemChannels.lifecycle.codec.encodeMessage(s.toString()),
    (_) {},
  );

  setUp(() {
    now = DateTime(2026, 10, 16, 12);
    ticks = 0;
  });

  test('ilk yüklemeden önce sayaç kurulmaz; görünürlük yüklemeden önce de bilinir', () {
    final p = make()..visible = false;
    addTearDown(p.dispose);
    expect(p.running, isFalse);
    p.start();
    expect(p.running, isFalse);
    p.visible = true;
    expect(p.running, isTrue);
    expect(ticks, 0);
  });

  test('görünmezken durur; dönünce süre dolduysa hemen bir kez, dolmadıysa yalnız sayaç', () {
    final p = make()..start();
    addTearDown(p.dispose);
    p.visible = false;
    now = now.add(const Duration(minutes: 30));
    p.visible = true;
    expect(p.running, isTrue);
    expect(ticks, 0);

    p.visible = false;
    now = now.add(const Duration(minutes: 31));
    p.visible = true;
    expect(ticks, 1);

    // Yeni yükleme süreyi baştan sayar.
    now = now.add(const Duration(hours: 2));
    p
      ..start()
      ..visible = false
      ..visible = true;
    expect(ticks, 1);
  });

  test('arka planda durur; öne gelince süre dolduysa hemen yenilenir', () async {
    final p = make()..start();
    addTearDown(() async {
      p.dispose();
      await lifecycle(AppLifecycleState.resumed);
    });
    await lifecycle(AppLifecycleState.paused);
    expect(p.running, isFalse);
    p
      ..visible = false
      ..visible = true; // üstteki sayfa kapandı ama uygulama hâlâ arka planda
    expect(p.running, isFalse);
    now = now.add(const Duration(hours: 2));
    await lifecycle(AppLifecycleState.resumed);
    expect(p.running, isTrue);
    expect(ticks, 1);
  });

  test('aralıkla yeniler; dispose sonrası durur', () async {
    final p = make(every: const Duration(milliseconds: 20))..start();
    for (var i = 0; i < 50 && ticks < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(ticks, greaterThanOrEqualTo(2));
    p.dispose();
    expect(p.running, isFalse);
    final at = ticks;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(ticks, at);
  });
}

import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_approval_poller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var ticks = 0;
  ChildApprovalPoller make({Duration every = const Duration(hours: 1)}) => ChildApprovalPoller(every: every, onTick: () => ticks++);

  setUp(() => ticks = 0);

  test('arka planda durur; öne gelince hemen bir kez sorar ve sayaç yeniden kurulur; inactive geçicidir', () {
    final p = make()..start();
    addTearDown(p.dispose);
    expect(p.running, isTrue);

    p.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(p.running, isTrue);
    p.didChangeAppLifecycleState(AppLifecycleState.hidden);
    expect(p.running, isFalse);
    p.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(ticks, 0);

    p.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(p.running, isFalse);
    p.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(p.running, isTrue);
    expect(ticks, 1);
  });

  test('durdurulmuşsa öne gelince sormaz; arka planda başlatılırsa öne gelene kadar beklenir', () {
    final p = make()..start();
    addTearDown(p.dispose);
    p
      ..stop()
      ..didChangeAppLifecycleState(AppLifecycleState.paused)
      ..didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(p.running, isFalse);
    expect(ticks, 0);

    p
      ..didChangeAppLifecycleState(AppLifecycleState.paused)
      ..start();
    expect(p.running, isFalse);
    p.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(p.running, isTrue);
    expect(ticks, 1);
  });

  test('aralıkla sorar; dispose sonrası durur', () async {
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

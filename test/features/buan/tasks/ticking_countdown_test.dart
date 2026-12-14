import 'package:bbb_genclik_kulubu_app/features/buan/tasks/widgets/ticking_countdown.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Sayaç gerçek saati (DateTime.now) okur: geçen süre runAsync ile gerçekten beklenir, periyodik zamanlayıcı pump ile işler.
  Widget countdown(DateTime deadline, VoidCallback onFinished) => Directionality(
    textDirection: TextDirection.ltr,
    child: TickingCountdown(deadline: deadline, onFinished: onFinished, builder: (_, hms) => Text(hms)),
  );

  testWidgets('geçmiş bir anla kurulan sayaç onFinished çağırmaz (yeniden yükleme döngüsü yok)', (tester) async {
    var fired = 0;
    await tester.pumpWidget(countdown(DateTime.now().subtract(const Duration(minutes: 2)), () => fired++));
    await tester.pump(const Duration(seconds: 5));
    expect(fired, 0);
    expect(find.text('00:00:00'), findsOneWidget);
  });

  testWidgets('gelecekteki an geçince bir kez çağrılır; yeni bitiş anıyla yeniden kurulur', (tester) async {
    var fired = 0;
    await tester.pumpWidget(countdown(DateTime.now().add(const Duration(milliseconds: 200)), () => fired++));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 1));
    expect(fired, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(fired, 1, reason: 'bir kez');

    // Aynı sayaç yeni (gelecek) bitiş anıyla güncellenince yeniden kurulur.
    await tester.pumpWidget(countdown(DateTime.now().add(const Duration(milliseconds: 200)), () => fired++));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 1));
    expect(fired, 2);

    // Geçmiş bitiş anıyla güncellenirse kurulmaz.
    await tester.pumpWidget(countdown(DateTime.now().subtract(const Duration(seconds: 30)), () => fired++));
    await tester.pump(const Duration(seconds: 3));
    expect(fired, 2);
  });
}

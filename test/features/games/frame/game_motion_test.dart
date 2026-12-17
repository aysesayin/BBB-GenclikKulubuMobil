import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

void main() {
  group('GameShake', () {
    const k = ValueKey('kutu');
    Widget app(Object? trigger, {bool reduce = false}) => frameTestApp(
      Center(child: GameShake(trigger: trigger, child: const SizedBox(key: k, width: 50, height: 50))),
      reduceMotion: reduce,
    );
    double x(WidgetTester t) => t.getTopLeft(find.byKey(k)).dx;

    testWidgets('ilk çizimde sallanmaz; tetik değişince sallanır, sonunda yerine döner', (t) async {
      await t.pumpWidget(app(0));
      final home = x(t);
      for (final ms in [16, 60, 120, 400]) {
        await t.pump(Duration(milliseconds: ms));
        expect(x(t), home, reason: 'ilk çizimden $ms ms sonra');
      }

      // Aynı tetikle yeniden çizim sallamaz.
      await t.pumpWidget(app(0));
      await t.pump(const Duration(milliseconds: 60));
      expect(x(t), home);

      await t.pumpWidget(app(1));
      await t.pump(const Duration(milliseconds: 50));
      expect(x(t), isNot(home));
      await t.pump(const Duration(milliseconds: 400));
      expect(x(t), home);

      // Her değişimde yeniden.
      await t.pumpWidget(app(2));
      await t.pump(const Duration(milliseconds: 50));
      expect(x(t), isNot(home));
      await t.pumpAndSettle();
      expect(x(t), home);
    });

    testWidgets('hareketi azalt: tetik hiç değişmeden ağaçtan kalkınca hata vermez', (t) async {
      await t.pumpWidget(app(0, reduce: true));
      await t.pumpWidget(frameTestApp(const SizedBox(), reduceMotion: true));
      expect(t.takeException(), isNull);
    });

    testWidgets('hareketi azalt: tetik değişse de kıpırdamaz', (t) async {
      await t.pumpWidget(app(0, reduce: true));
      final home = x(t);
      await t.pumpWidget(app(1, reduce: true));
      for (final ms in [16, 50, 100, 200]) {
        await t.pump(Duration(milliseconds: ms));
        expect(x(t), home);
      }
    });
  });

  group('GamePopIn', () {
    ScaleTransition scale(WidgetTester t) =>
        t.widget<ScaleTransition>(find.descendant(of: find.byType(GamePopIn), matching: find.byType(ScaleTransition)));
    FadeTransition fade(WidgetTester t) =>
        t.widget<FadeTransition>(find.descendant(of: find.byType(GamePopIn), matching: find.byType(FadeTransition)));

    testWidgets('küçük ve saydam başlar, büyüyüp belirerek tam hâline gelir; bir kez', (t) async {
      await t.pumpWidget(frameTestApp(const Center(child: GamePopIn(child: Text('rozet')))));
      expect(scale(t).scale.value, lessThan(1));
      expect(fade(t).opacity.value, 0);
      await t.pump(const Duration(milliseconds: 120));
      expect(fade(t).opacity.value, inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(scale(t).scale.value, 1);
      expect(fade(t).opacity.value, 1);

      // Yeniden çizim tekrar oynatmaz.
      await t.pumpWidget(frameTestApp(const Center(child: GamePopIn(child: Text('rozet')))));
      await t.pump();
      expect(fade(t).opacity.value, 1);
    });

    testWidgets('gecikme süresince görünmez, sonra belirir; ekran okuyucu baştan görür', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        frameTestApp(const Center(child: GamePopIn(delay: Duration(milliseconds: 200), child: Text('adım')))),
      );
      await t.pump(const Duration(milliseconds: 150));
      expect(fade(t).opacity.value, 0);
      expect(find.bySemanticsLabel('adım'), findsOneWidget);
      await t.pumpAndSettle();
      expect(fade(t).opacity.value, 1);
      handle.dispose();
    });

    testWidgets('hareketi azalt: hemen son hâli (ölçek / saydamlık yok)', (t) async {
      await t.pumpWidget(frameTestApp(const Center(child: GamePopIn(child: Text('rozet'))), reduceMotion: true));
      expect(find.descendant(of: find.byType(GamePopIn), matching: find.byType(ScaleTransition)), findsNothing);
      expect(find.descendant(of: find.byType(GamePopIn), matching: find.byType(FadeTransition)), findsNothing);
      expect(find.text('rozet'), findsOneWidget);
    });
  });

  group('GameCountUp', () {
    Widget app(int value, {bool reduce = false, String Function(int)? format}) =>
        frameTestApp(Center(child: GameCountUp(value: value, format: format)), reduceMotion: reduce);
    int shown(WidgetTester t) =>
        int.parse(t.widget<Text>(find.descendant(of: find.byType(GameCountUp), matching: find.byType(Text))).data!);

    testWidgets('0\'dan sayar, değerde biter; ekran okuyucu baştan son değeri okur', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(app(12));
      expect(shown(t), 0);
      expect(find.bySemanticsLabel('12'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 300));
      expect(shown(t), inExclusiveRange(0, 12));
      await t.pumpAndSettle();
      expect(shown(t), 12);
      handle.dispose();
    });

    testWidgets('değer değişince eski değerden yenisine sayar', (t) async {
      await t.pumpWidget(app(12));
      await t.pumpAndSettle();
      await t.pumpWidget(app(20));
      await t.pump(const Duration(milliseconds: 200));
      expect(shown(t), inInclusiveRange(12, 19));
      await t.pumpAndSettle();
      expect(shown(t), 20);
    });

    testWidgets('hareketi azalt: son değer hemen', (t) async {
      await t.pumpWidget(app(1250, reduce: true, format: (n) => '$n'));
      expect(shown(t), 1250);
    });
  });
}

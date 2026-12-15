import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/app_button.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/chips.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/pressable.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Temadaki etkileşim kuralları: basınca küçülme + örtü, "hareketi azalt"ta küçülmeme, klavyeyle tetikleme,
/// pasifte dokunulmama; Material bileşenleri aynı örtüyü temadan alır.
void main() {
  Widget app(Widget child, {bool reduce = false}) => MaterialApp(
    theme: AppTheme.light,
    home: Builder(
      builder: (c) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );

  double scaleOf(WidgetTester tester) {
    final t = tester.widget<Transform>(find.descendant(of: find.byType(Pressable), matching: find.byType(Transform)).first);
    return t.transform.entry(0, 0);
  }

  Widget box({VoidCallback? onTap, PressScale scale = PressScale.regular, void Function(Set<WidgetState>)? seen}) => Pressable(
    onTap: onTap,
    scale: scale,
    borderRadius: BorderRadius.circular(16),
    builder: (context, states) {
      seen?.call(states);
      return const SizedBox(width: 120, height: 48, child: Text('Kutu'));
    },
  );

  testWidgets('basılıyken küçülür ve "pressed" durumu görünür; bırakınca geri gelir ve dokunma çalışır', (tester) async {
    var taps = 0;
    var states = <WidgetState>{};
    await tester.pumpWidget(app(box(onTap: () => taps++, seen: (s) => states = s)));
    expect(scaleOf(tester), 1);

    final gesture = await tester.startGesture(tester.getCenter(find.text('Kutu')));
    await tester.pump(const Duration(milliseconds: 150)); // dokunma gecikmesi (kPressTimeout) geçti
    await tester.pump(const Duration(milliseconds: 100));
    expect(states, contains(WidgetState.pressed));
    expect(scaleOf(tester), closeTo(AppInteraction.of(AppPalette.light).pressedScale, .001));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(states, isNot(contains(WidgetState.pressed)));
    expect(scaleOf(tester), closeTo(1, .001));
  });

  testWidgets('çok kısa dokunuşta da basış görünür (en az basma süresi kadar)', (tester) async {
    var pressedSeen = false;
    await tester.pumpWidget(app(box(onTap: () {}, seen: (s) => pressedSeen |= s.contains(WidgetState.pressed))));
    await tester.tap(find.text('Kutu'));
    await tester.pump(); // animasyon bu karede başlar
    await tester.pump(const Duration(milliseconds: 40));
    expect(pressedSeen, isTrue);
    expect(scaleOf(tester), lessThan(1));
    await tester.pumpAndSettle();
    expect(scaleOf(tester), closeTo(1, .001));
  });

  testWidgets('"hareketi azalt"ta küçülmez', (tester) async {
    await tester.pumpWidget(app(box(onTap: () {}), reduce: true));
    final gesture = await tester.startGesture(tester.getCenter(find.text('Kutu')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(scaleOf(tester), 1);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('onTap null → pasif: dokunulmaz, "disabled" durumu ve erişilebilirlikte devre dışı', (tester) async {
    final handle = tester.ensureSemantics();
    var states = <WidgetState>{};
    await tester.pumpWidget(app(box(seen: (s) => states = s)));
    await tester.tap(find.text('Kutu'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 250));
    expect(states, contains(WidgetState.disabled));
    expect(scaleOf(tester), 1);
    expect(
      tester.getSemantics(find.byType(Pressable)),
      containsSemantics(isButton: true, hasEnabledState: true, isEnabled: false, label: 'Kutu'),
    );
    handle.dispose();
  });

  testWidgets('basılıyken ağaçtan kalkarsa hata vermez', (tester) async {
    await tester.pumpWidget(app(box(onTap: () {})));
    final gesture = await tester.startGesture(tester.getCenter(find.text('Kutu')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpWidget(app(const SizedBox()));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('klavyeyle odaklanır ve Enter ile tetiklenir', (tester) async {
    var taps = 0;
    var states = <WidgetState>{};
    await tester.pumpWidget(app(box(onTap: () => taps++, seen: (s) => states = s)));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(states, contains(WidgetState.focused));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('ortak bileşenler temadaki davranışı kullanır: AppButton, AppIconButton, FilterPill', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app(Column(mainAxisSize: MainAxisSize.min, children: [
      AppButton.outline(label: 'Takvime ekle', onPressed: () => taps++, expand: false),
      AppIconButton(icon: 'M4 12h16', semanticLabel: 'Geri', onPressed: () => taps++),
      FilterPill(label: 'Spor', selected: true, onTap: () => taps++),
    ])));
    expect(find.byType(Pressable), findsNWidgets(3));
    for (final f in [find.text('Takvime ekle'), find.bySemanticsLabel('Geri'), find.text('Spor')]) {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    expect(taps, 3);
  });

  test('Material bileşenleri aynı örtüyü temadan alır (TextButton turkuaz, IconButton ink)', () {
    final theme = AppTheme.light;
    const p = AppPalette.light;
    final ix = theme.extension<AppInteraction>()!;
    final pressed = {WidgetState.pressed};
    expect(theme.textButtonTheme.style!.overlayColor!.resolve(pressed), p.teal.withValues(alpha: ix.pressedOpacity));
    expect(theme.iconButtonTheme.style!.overlayColor!.resolve(pressed), p.ink.withValues(alpha: ix.pressedOpacity));
    expect(theme.textButtonTheme.style!.overlayColor!.resolve({WidgetState.disabled, WidgetState.pressed}), Colors.transparent);
    expect(theme.checkboxTheme.overlayColor!.resolve({WidgetState.hovered}), p.teal.withValues(alpha: ix.hoverOpacity));
    expect(theme.textSelectionTheme.cursorColor, p.teal);
    expect(AppTheme.dark.extension<AppInteraction>()!.overlayBase, AppPalette.dark.ink);
  });
}

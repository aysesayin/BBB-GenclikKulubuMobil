import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

void main() {
  BoxDecoration layer(WidgetTester t, DecorationPosition position) => t
      .widgetList<DecoratedBox>(find.descendant(of: find.byType(GameSurface), matching: find.byType(DecoratedBox)))
      .firstWhere((d) => d.position == position)
      .decoration as BoxDecoration;

  Color fill(WidgetTester t) => layer(t, DecorationPosition.background).color!;
  Color border(WidgetTester t) => (layer(t, DecorationPosition.foreground).border! as Border).top.color;
  Color textColor(WidgetTester t, String text) => t.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText))).text.style!.color!;

  for (final dark in [false, true]) {
    final theme = dark ? 'koyu' : 'açık';
    final palette = dark ? AppPalette.dark : AppPalette.light;

    testWidgets('$theme tema: her ton paletteki dolgu, çerçeve ve yazı rengiyle çizilir', (t) async {
      for (final tone in GameSurfaceTone.values) {
        await t.pumpWidget(frameTestApp(Center(child: GameSurface(tone: tone, child: const Text('A'))), dark: dark));
        await t.pumpAndSettle();
        final c = GameSurface.colorsOf(palette, tone);
        expect(fill(t), c.fill, reason: '$tone dolgu');
        expect(border(t), c.border, reason: '$tone çerçeve');
        expect(textColor(t, 'A'), c.foreground, reason: '$tone yazı');
        expect(layer(t, DecorationPosition.background).boxShadow, c.raised ? isNotEmpty : isEmpty, reason: '$tone gölge');
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('$theme tema: tonlar ayırt edilir, yazı zeminden ayrışır', (t) async {
      final fills = {for (final tone in GameSurfaceTone.values) GameSurface.colorsOf(palette, tone).fill};
      // muted ve locked aynı zemin (sf2) üstünde çerçeveyle ayrılır; geri kalan dört ton ayrı renk.
      expect(fills.length, GameSurfaceTone.values.length - 1);
      for (final tone in GameSurfaceTone.values) {
        final c = GameSurface.colorsOf(palette, tone);
        expect(c.foreground, isNot(c.fill));
      }
    });
  }

  testWidgets('verilen color / borderColor tonun yerine geçer', (t) async {
    await t.pumpWidget(
      frameTestApp(const Center(child: GameSurface(color: Colors.amber, borderColor: Colors.indigo, child: Text('A')))),
    );
    expect(fill(t), Colors.amber);
    expect(border(t), Colors.indigo);
  });

  testWidgets('ton değişimi ~180 ms\'de geçer; hareketi azaltta hemen', (t) async {
    const p = AppPalette.light;
    Widget app(GameSurfaceTone tone, {bool reduce = false}) =>
        frameTestApp(Center(child: GameSurface(tone: tone, child: const Text('A'))), reduceMotion: reduce);

    await t.pumpWidget(app(GameSurfaceTone.plain));
    await t.pumpWidget(app(GameSurfaceTone.correct));
    await t.pump(const Duration(milliseconds: 90));
    expect(fill(t), isNot(p.sf));
    expect(fill(t), isNot(p.successSoft));
    await t.pump(const Duration(milliseconds: 100));
    expect(fill(t), p.successSoft);

    await t.pumpWidget(app(GameSurfaceTone.plain, reduce: true));
    await t.pumpWidget(app(GameSurfaceTone.wrong, reduce: true));
    await t.pump();
    expect(fill(t), p.errorSoft);
  });

  testWidgets('selected: true düz tonu seçili çizer; dokunulabilir karo onTap\'i çağırır ve "seçili" der', (t) async {
    final handle = t.ensureSemantics();
    var taps = 0;
    await t.pumpWidget(
      frameTestApp(
        Center(
          child: GameSurface(selected: true, semanticLabel: 'Uludağ', onTap: () => taps++, child: const Text('Uludağ')),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(fill(t), AppPalette.light.tealS);
    expect(t.getSemantics(find.bySemanticsLabel('Uludağ')), containsSemantics(label: 'Uludağ', isSelected: true, isButton: true));
    await t.tap(find.text('Uludağ'));
    await t.pumpAndSettle();
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('çerçeve kalınlaşınca içerik yerinden oynamaz', (t) async {
    const k = ValueKey('içerik');
    Widget app(GameSurfaceTone tone) =>
        frameTestApp(Center(child: GameSurface(tone: tone, padding: const EdgeInsets.all(10), child: const SizedBox(key: k, width: 40, height: 40))));
    await t.pumpWidget(app(GameSurfaceTone.plain));
    final before = t.getTopLeft(find.byKey(k));
    await t.pumpWidget(app(GameSurfaceTone.selected));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byKey(k)), before);
  });

  testWidgets('dokunulabilir düz karo denetim sınırı rengiyle (borderStrong) çizilir; verilen borderColor öncelikli', (t) async {
    for (final dark in [false, true]) {
      final p = dark ? AppPalette.dark : AppPalette.light;
      await t.pumpWidget(frameTestApp(Center(child: GameSurface(onTap: () {}, child: const Text('A'))), dark: dark));
      await t.pumpAndSettle();
      expect(border(t), p.borderStrong);
      // Seçili / doğru gibi tonlar kendi çerçevesiyle.
      await t.pumpWidget(frameTestApp(Center(child: GameSurface(tone: GameSurfaceTone.correct, onTap: () {}, child: const Text('A'))), dark: dark));
      await t.pumpAndSettle();
      expect(border(t), p.success);
    }
    await t.pumpWidget(frameTestApp(Center(child: GameSurface(onTap: () {}, borderColor: Colors.indigo, child: const Text('A')))));
    await t.pumpAndSettle();
    expect(border(t), Colors.indigo);
  });

  testWidgets('mark: tonun işareti köşede (✓ ✕ kilit), düz ve sönükte yok; badge işaretin yerine geçer', (t) async {
    Finder icon(String path) => find.descendant(of: find.byType(GameSurface), matching: find.byWidgetPredicate((w) => w is AppIcon && w.path == path));
    for (final tone in GameSurfaceTone.values) {
      await t.pumpWidget(frameTestApp(Center(child: GameSurface(tone: tone, mark: true, child: const SizedBox(width: 80, height: 60)))));
      await t.pumpAndSettle();
      final path = GameSurface.markIconOf(tone);
      expect(find.descendant(of: find.byType(GameSurface), matching: find.byType(AppIcon)), path == null ? findsNothing : findsOneWidget, reason: '$tone');
      if (path != null) expect(icon(path), findsOneWidget, reason: '$tone');
    }
    expect(GameSurface.markIconOf(GameSurfaceTone.wrong), AppIcons.close);
    expect(GameSurface.markIconOf(GameSurfaceTone.locked), AppIcons.lock);

    await t.pumpWidget(
      frameTestApp(const Center(child: GameSurface(tone: GameSurfaceTone.correct, mark: true, badge: Text('3'), child: SizedBox(width: 80, height: 60)))),
    );
    expect(find.text('3'), findsOneWidget);
    expect(find.descendant(of: find.byType(GameSurface), matching: find.byType(AppIcon)), findsNothing);
  });

  testWidgets('mark açıkken ton değişimi içeriği yeniden kurmaz (içerideki durum korunur)', (t) async {
    final inits = <int>[];
    Widget app(GameSurfaceTone tone) => frameTestApp(Center(child: GameSurface(tone: tone, mark: true, child: _Probe(onInit: () => inits.add(1)))));
    await t.pumpWidget(app(GameSurfaceTone.plain));
    await t.pumpWidget(app(GameSurfaceTone.correct));
    await t.pumpAndSettle();
    await t.pumpWidget(app(GameSurfaceTone.wrong));
    await t.pumpAndSettle();
    expect(inits, hasLength(1));
  });

  testWidgets('hareketi azalt: işaret hemen, ölçek / saydamlık geçişi yok', (t) async {
    await t.pumpWidget(
      frameTestApp(const Center(child: GameSurface(tone: GameSurfaceTone.wrong, mark: true, child: SizedBox(width: 80, height: 60))), reduceMotion: true),
    );
    expect(find.descendant(of: find.byType(GameSurface), matching: find.byType(ScaleTransition)), findsNothing);
    expect(find.descendant(of: find.byType(GameSurface), matching: find.byType(AppIcon)), findsOneWidget);
  });
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 80, height: 60);
}

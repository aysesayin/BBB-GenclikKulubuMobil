import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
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
}

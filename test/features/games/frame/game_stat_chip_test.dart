import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

void main() {
  BoxDecoration chipDecoration(WidgetTester t) =>
      t
              .widget<Container>(find.descendant(of: find.byType(GameStatChip), matching: find.byType(Container)).first)
              .decoration!
          as BoxDecoration;

  group('GameStatChip', () {
    testWidgets('değer + etiket + ikon; ekran okuyucu "etiket: değer" okur', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        frameTestApp(
          const Center(
            child: GameStatChip(icon: AppIcons.clock, value: '0:42', label: 'Süre'),
          ),
        ),
      );
      expect(find.text('0:42 Süre'), findsOneWidget);
      expect(find.byType(AppIcon), findsOneWidget);
      expect(find.bySemanticsLabel('Süre: 0:42'), findsOneWidget);
      expect(chipDecoration(t).color, AppPalette.light.sf);
      handle.dispose();
    });

    testWidgets('etiketsiz: yalnız değer okunur; semanticLabel verilirse o okunur', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(frameTestApp(const Center(child: GameStatChip(value: '3/6'))));
      expect(find.bySemanticsLabel('3/6'), findsOneWidget);
      expect(find.byType(AppIcon), findsNothing);

      await t.pumpWidget(
        frameTestApp(
          const Center(
            child: GameStatChip(value: '1', label: 'hamle', semanticLabel: 'Hamle: 1'),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Hamle: 1'), findsOneWidget);
      handle.dispose();
    });

    for (final dark in [false, true]) {
      testWidgets('uyarı (${dark ? 'koyu' : 'açık'}): kırmızı zemin, kalın çerçeve, ikon yoksa bilgi ikonu', (t) async {
        final p = dark ? AppPalette.dark : AppPalette.light;
        await t.pumpWidget(
          frameTestApp(
            const Center(child: GameStatChip(value: '0:05', alert: true)),
            dark: dark,
          ),
        );
        await t.pumpAndSettle();
        final d = chipDecoration(t);
        expect(d.color, p.errorSoft);
        expect((d.border! as Border).top.width, 2);
        expect(t.widget<AppIcon>(find.byType(AppIcon)).path, AppIcons.info);
      });
    }
  });

  for (final (name, locale) in frameLocales) {
    testWidgets('GameStatBar 320 px, yazı 2.0, $name: alt satıra kırılır, taşmaz', (t) async {
      setScreen(t, const Size(320, 568));
      await t.pumpWidget(
        frameTestApp(
          const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(20),
              child: GameStatBar(
                children: [
                  GameStatChip(icon: AppIcons.clock, value: '12:05', label: 'Süre'),
                  GameStatChip(icon: AppIcons.flame, value: '128', label: 'Hamle'),
                  GameStatChip(icon: AppIcons.trophy, value: '1.250', label: 'En iyi', alert: true),
                ],
              ),
            ),
          ),
          locale: locale,
          scale: 2,
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  group('GameLook', () {
    test('her oyunun kendi ikonu; bilinmeyende genel oyun ikonu', () {
      expect(GameLook.iconOf(GameIds.groups), GameIcons.groups);
      expect(GameLook.iconOf(GameIds.speedTap), GameIcons.speedTap);
      expect(GameLook.iconOf(GameIds.whereIsIt), AppIcons.pin);
      expect(GameLook.iconOf('bilinmeyen'), AppIcons.game);
      expect(GameLook.iconOf(null), AppIcons.game);
    });

    test('pastel karo üstünde onTile; bilinmeyende turkuaz yumuşak ton üstünde turkuaz', () {
      const p = AppPalette.light;
      expect(GameLook.tileOf(p, GameIds.older), p.tile3);
      expect(GameLook.onTileOf(p, GameIds.older), p.onTile);
      expect(GameLook.tileOf(p, null), p.tealS);
      expect(GameLook.onTileOf(p, null), p.teal);
    });
  });
}

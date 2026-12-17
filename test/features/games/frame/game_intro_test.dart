import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_icons.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'frame_test_app.dart';

void main() {
  late CacheStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = CacheStore(await SharedPreferences.getInstance());
    await sl.reset();
  });

  tearDown(() => sl.reset());

  const steps = [
    GameIntroStep(icon: AppIcons.grid, text: '16 kelimede 4 gizli grup var.'),
    GameIntroStep(icon: Icons.touch_app, text: 'Aynı gruptan 4 kelime seç, Gönder\'e bas.'),
    GameIntroStep(icon: AppIcons.flame, text: '4 hata hakkın var.'),
  ];

  /// Düğmeye basınca [onPressed] çalışır (tanıtım bir bağlamdan açılır).
  Widget host(void Function(BuildContext) onPressed, {Locale locale = const Locale('tr'), double scale = 1}) => frameTestApp(
    Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => onPressed(c), child: const Text('aç'))))),
    locale: locale,
    scale: scale,
  );

  testWidgets('show: başlık, adımlar ve "Anladım"; Anladım kapatır', (t) async {
    await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: 'Dörtlü Bul', steps: steps))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Nasıl oynanır?'), findsOneWidget);
    expect(find.text('Dörtlü Bul'), findsOneWidget);
    for (final s in steps) {
      expect(find.text(s.text), findsOneWidget);
    }
    expect(find.byIcon(Icons.touch_app), findsOneWidget);
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(find.text('Dörtlü Bul'), findsNothing);
  });

  testWidgets('başlık karosu oyunun ikonu ve rengiyle; adımlar numaralı; "?" (show) ile ilk tanıtım aynı', (t) async {
    Finder headerIcon(String path) => find.byWidgetPredicate((w) => w is AppIcon && w.path == path);
    await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: 'Dörtlü Bul', steps: steps, gameId: GameIds.groups))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(headerIcon(GameIcons.groups), findsOneWidget);
    final tile = t.widget<Container>(find.ancestor(of: headerIcon(GameIcons.groups), matching: find.byType(Container)).first);
    expect((tile.decoration! as BoxDecoration).color, GameLook.tileOf(AppPalette.light, GameIds.groups));
    for (final n in ['1', '2', '3']) {
      expect(find.text(n), findsOneWidget);
    }
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();

    // maybeShowOnce da oyunun ikonunu gösterir.
    await t.pumpWidget(host((c) => unawaited(GameIntro.maybeShowOnce(c, gameId: GameIds.sudoku, title: 'Mini Sudoku', steps: steps, store: store))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(headerIcon(GameIcons.sudoku), findsOneWidget);
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();

    // icon / color verilirse onlar; gameId yoksa genel oyun ikonu.
    await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: 'Oyun', steps: steps, icon: AppIcons.trophy, color: AppPalette.light.tile1))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(headerIcon(AppIcons.trophy), findsOneWidget);
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: 'Oyun', steps: steps))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(headerIcon(AppIcons.game), findsOneWidget);
  });

  for (final (size, scale) in [(const Size(360, 640), 1.0), (const Size(360, 640), 2.0), (const Size(640, 360), 2.0)]) {
    testWidgets('${size.width.round()}×${size.height.round()} yazı $scale: uzun adımlarda "Anladım" kaydırmadan görünür', (t) async {
      setScreen(t, size);
      final long = [
        for (var i = 0; i < 4; i++)
          GameIntroStep(icon: AppIcons.grid, text: 'Uzun bir adım açıklaması: kelimeleri seç, gruplarını bul, dört hata hakkını iyi kullan. $i'),
      ];
      await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: 'Dörtlü Bul', steps: long, gameId: GameIds.groups)), scale: scale));
      await t.tap(find.text('aç'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final button = t.getRect(find.widgetWithText(AppButton, 'Anladım'));
      expect(button.bottom, lessThanOrEqualTo(size.height));
      expect(button.top, greaterThan(0));
      await t.tap(find.text('Anladım'));
      await t.pumpAndSettle();
      expect(find.text('Dörtlü Bul'), findsNothing);
    });
  }

  testWidgets('"Anladım" büyük düğme (56 px)', (t) async {
    await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: 'Dörtlü Bul', steps: steps))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(t.widget<AppButton>(find.widgetWithText(AppButton, 'Anladım')).size, AppButtonSize.large);
    expect(t.getSize(find.widgetWithText(AppButton, 'Anladım')).height, greaterThanOrEqualTo(56));
  });

  testWidgets('başlık "Nasıl oynanır?" ise üst satır tekrar etmez', (t) async {
    await t.pumpWidget(host((c) => unawaited(GameIntro.show(c, title: c.l10n.gameWordHelpTitle, steps: steps))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Nasıl oynanır?'), findsOneWidget);
  });

  testWidgets('maybeShowOnce: ilk açılışta gösterir, sonra bir daha göstermez; çıkışta silinmez', (t) async {
    final shown = <bool>[];
    await t.pumpWidget(
      host((c) => GameIntro.maybeShowOnce(c, gameId: GameIds.groups, title: 'Dörtlü Bul', steps: steps, store: store).then(shown.add)),
    );

    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsOneWidget);
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(shown, [true]);

    final key = GameIntro.storeKey(GameIds.groups);
    expect(key.startsWith('user.'), isFalse);
    expect(store.readBool(key), isTrue);

    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);
    expect(shown, [true, false]);

    // Çıkış (API + `user.` kayıtları silinir) sonrasında da gösterilmez.
    await store.clearApiCache();
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);
    expect(shown, [true, false, false]);

    // Başka oyunun tanıtımı ayrı.
    await t.pumpWidget(
      host((c) => GameIntro.maybeShowOnce(c, gameId: GameIds.older, title: 'Hangisi Daha Eski?', steps: steps, store: store).then(shown.add)),
    );
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Hangisi Daha Eski?'), findsOneWidget);
  });

  testWidgets('maybeShowOnce: depo verilmezse servis bulucudaki CacheStore kullanılır', (t) async {
    sl.registerSingleton<CacheStore>(store);
    await t.pumpWidget(host((c) => unawaited(GameIntro.maybeShowOnce(c, gameId: GameIds.puzzle, title: 'Bursa Yapbozu', steps: steps))));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Bursa Yapbozu'), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.puzzle)), isTrue);
  });

  testWidgets('maybeShowOnce: önceden görüldüyse hiç açılmaz', (t) async {
    await store.writeBool(GameIntro.storeKey(GameIds.dailyWord), value: true);
    final shown = <bool>[];
    await t.pumpWidget(
      host((c) => GameIntro.maybeShowOnce(c, gameId: GameIds.dailyWord, title: 'Günün Kelimesi', steps: steps, store: store).then(shown.add)),
    );
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);
    expect(shown, [false]);
  });

  for (final (name, locale) in frameLocales) {
    testWidgets('320 px, yazı 2.0, $name: 4 adım + örnek taşmaz', (t) async {
      setScreen(t, const Size(320, 568));
      await t.pumpWidget(
        host(
          (c) => unawaited(
            GameIntro.show(
              c,
              title: c.l10n.gameNameOlder,
              steps: [
                GameIntroStep(icon: AppIcons.building, text: c.l10n.gameGroupsHelpBody),
                GameIntroStep(
                  icon: AppIcons.check,
                  text: c.l10n.gameGroupsOneAway,
                  example: GameSurface(tone: GameSurfaceTone.correct, padding: const EdgeInsets.all(8), child: Text(c.l10n.gameFrameStatCorrect)),
                ),
                GameIntroStep(icon: AppIcons.flame, text: c.l10n.gameGroupsWrong),
                GameIntroStep(icon: AppIcons.trophy, text: c.l10n.gameFrameWon),
              ],
            ),
          ),
          locale: locale,
          scale: 2,
        ),
      );
      await t.tap(find.text('aç'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text(locale.languageCode == 'tr' ? 'Anladım' : 'Got it'), findsOneWidget);
    });
  }
}

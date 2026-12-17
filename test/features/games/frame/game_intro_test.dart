import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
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

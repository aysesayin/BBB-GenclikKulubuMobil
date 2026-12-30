import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_reward_note.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/next_puzzle_countdown.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

void main() {
  const game = Game(id: GameIds.groups, title: 'Dörtlü Bul', reward: 20);
  final nextAt = DateTime(2026, 12, 17);
  final now = DateTime(2026, 12, 16, 23);

  Widget app(Widget panel, {Locale locale = const Locale('tr'), double scale = 1, bool reduce = false}) =>
      frameTestApp(GameScaffold(title: 'Dörtlü Bul', body: panel), locale: locale, scale: scale, reduceMotion: reduce);

  Finder inPanel(Finder f) => find.descendant(of: find.byType(GameResultPanel), matching: f);

  testWidgets('yalnız zorunlu parçalar: rozet + başlık; eksik parça ve boşluğu yok', (t) async {
    await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', caption: '')));
    await t.pumpAndSettle();
    expect(find.text('Tebrikler!'), findsOneWidget);
    // Rozet, bir boşluk, başlık: başka parça yok.
    expect(t.widget<Column>(inPanel(find.byType(Column)).first).children, hasLength(3));
    expect(inPanel(find.byType(GameSurface)), findsNothing);
    expect(find.text('Sonucu paylaş'), findsNothing);
    expect(find.byType(GameRewardNote), findsNothing);
    expect(find.byType(NextPuzzleCountdown), findsNothing);
    expect(find.text('Sonucun gönderiliyor…'), findsNothing);
    expect(find.text('Tekrar dene'), findsNothing);
  });

  testWidgets('bütün parçalar sırasıyla: rozet, başlık, açıklama, istatistik, önizleme, sıradaki, paylaş, puan, sayaç', (t) async {
    setScreen(t, const Size(390, 1400));
    await t.pumpWidget(
      app(
        GameResultPanel(
          success: true,
          headline: 'Tebrikler!',
          caption: 'Hiç hata yapmadan!',
          stats: const [
            GameStat(label: 'Hamle', value: '12', countTo: 12),
            GameStat(label: 'Hata', value: '0'),
          ],
          preview: const Text('ızgara'),
          next: const Text('Sıradaki oyun'),
          shareText: 'Dörtlü Bul · 16.12.2026',
          game: game,
          result: const GameScoreResult(awarded: 20),
          nextAt: nextAt,
          now: now,
        ),
      ),
    );
    await t.pumpAndSettle();
    final ys = [
      t.getCenter(inPanel(find.byType(AppIcon)).first).dy,
      t.getCenter(find.text('Tebrikler!')).dy,
      t.getCenter(find.text('Hiç hata yapmadan!')).dy,
      t.getCenter(find.text('Hamle')).dy,
      t.getCenter(find.text('ızgara')).dy,
      t.getCenter(find.text('Sıradaki oyun')).dy,
      t.getCenter(find.text('Sonucu paylaş')).dy,
      t.getCenter(find.text('+20 BUAN')).dy,
      t.getCenter(find.byType(NextPuzzleCountdown)).dy,
    ];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: '${i + 1}. parça bir öncekinin altında');
    }
    // Sayaç `now`'dan beri geçen gerçek süreyle ilerler (test makinesi yavaşsa bir saniye eksilebilir).
    expect(find.textContaining(RegExp(r'^Yeni bulmaca (01:00:00|00:59:5\d) sonra$')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sayan istatistik değerinde biter; süre dakika:saniye sayar', (t) async {
    await t.pumpWidget(
      app(
        GameResultPanel(
          success: true,
          headline: 'Tebrikler!',
          stats: [
            const GameStat(label: 'Hamle', value: '12', countTo: 12),
            GameStat.time(label: 'Süre', value: const Duration(minutes: 1, seconds: 23)),
          ],
        ),
      ),
    );
    expect(find.text('12'), findsNothing);
    expect(find.text('1:23'), findsNothing);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('12'), findsNothing);
    expect(find.textContaining(RegExp(r'^\d+:\d\d$')), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('1:23'), findsOneWidget);
    expect(find.text('Hamle'), findsOneWidget);
    expect(find.text('Süre'), findsOneWidget);
  });

  testWidgets('ekran okuyucu istatistiği "etiket: değer" diye okur', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      app(const GameResultPanel(success: true, headline: 'Tebrikler!', stats: [GameStat(label: 'Hamle', value: '12', countTo: 12)])),
    );
    expect(find.bySemanticsLabel('Hamle: 12'), findsOneWidget);
    await t.pumpAndSettle();
    handle.dispose();
  });

  group('puan satırı', () {
    testWidgets('gönderiliyor → gönderilemedi + Tekrar dene → puan', (t) async {
      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', game: game, submitting: true)));
      expect(find.text('Sonucun gönderiliyor…'), findsOneWidget);

      var retries = 0;
      await t.pumpWidget(
        app(GameResultPanel(success: true, headline: 'Tebrikler!', game: game, submitFailed: true, onRetry: () => retries++)),
      );
      expect(find.text('Sonucun gönderiliyor…'), findsNothing);
      expect(find.textContaining('Sonucun gönderilemedi'), findsOneWidget);
      await t.tap(find.text('Tekrar dene'));
      await t.pumpAndSettle();
      expect(retries, 1);

      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', game: game, result: GameScoreResult(awarded: 20))));
      expect(find.text('+20 BUAN'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsNothing);
    });

    testWidgets('dönemin puanı alındıysa onu yazar; puansız oyunda hiç çizilmez', (t) async {
      await t.pumpWidget(
        app(const GameResultPanel(success: true, headline: 'Tebrikler!', result: GameScoreResult(alreadyClaimed: true))),
      );
      expect(find.byType(GameRewardNote), findsOneWidget);

      await t.pumpWidget(
        app(
          const GameResultPanel(
            success: true,
            headline: 'Tebrikler!',
            game: Game(id: GameIds.groups, title: 'Dörtlü Bul'),
            result: GameScoreResult(signInRequired: true),
            submitFailed: true,
          ),
        ),
      );
      expect(find.byType(GameRewardNote), findsNothing);
      expect(find.textContaining('Sonucun gönderilemedi'), findsNothing);
      expect(t.widget<Column>(inPanel(find.byType(Column)).first).children, hasLength(3));
    });

    testWidgets('puan da uyarı da yoksa (0 BUAN) boş satır bırakmaz', (t) async {
      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', game: game, result: GameScoreResult())));
      expect(find.byType(GameRewardNote), findsNothing);
      expect(t.widget<Column>(inPanel(find.byType(Column)).first).children, hasLength(3));
    });
  });

  group('sıradaki (next) yeri', () {
    GameResultPanel panel(Widget? next, {required bool share}) => GameResultPanel(
      success: true,
      headline: 'Tebrikler!',
      stats: const [GameStat(label: 'Hamle', value: '12')],
      preview: const SizedBox(key: Key('preview'), height: 40),
      next: next,
      shareText: share ? 'paylaşım' : null,
      game: game,
      result: const GameScoreResult(awarded: 20),
    );

    Future<double> height(WidgetTester t, Widget? next, {required bool share}) async {
      await t.pumpWidget(app(panel(next, share: share)));
      await t.pumpAndSettle();
      return t.getSize(find.byType(GameResultPanel)).height;
    }

    for (final share in [true, false]) {
      testWidgets('hiçbir şey çizmeyen next boşluk bırakmaz: next: null ile aynı yükseklik (paylaş ${share ? 'var' : 'yok'})', (
        t,
      ) async {
        final none = await height(t, null, share: share);
        // Günlük kayıt DI'da yok: GameNextButton gerçek oyunlardaki gibi SizedBox.shrink çizer.
        expect(await height(t, const GameNextButton(gameId: GameIds.puzzle), share: share), none);
        expect(find.byType(GameNextButton), findsOneWidget);
        expect(await height(t, const SizedBox.shrink(), share: share), none);
      });
    }

    testWidgets('görünen next: önizlemeye 20, paylaşa 10 boşluk; paylaş yoksa puana 16', (t) async {
      const next = SizedBox(key: Key('next'), height: 48);
      final preview = find.byKey(const Key('preview'));
      final nextBox = find.byKey(const Key('next'));
      final shareButton = inPanel(find.byType(AppButton));

      await height(t, next, share: true);
      expect(t.getRect(nextBox).top - t.getRect(preview).bottom, 20);
      expect(t.getRect(shareButton).top - t.getRect(nextBox).bottom, 10);

      await height(t, next, share: false);
      expect(t.getRect(find.byType(GameRewardNote)).top - t.getRect(nextBox).bottom, 16);

      await height(t, null, share: true);
      expect(t.getRect(shareButton).top - t.getRect(preview).bottom, 20, reason: 'next yokken paylaş eski yerinde');
    });
  });

  group('yeni bulmaca sayacı', () {
    testWidgets('saat kaynağıyla saniyede bir ilerler; gece yarısı onNextDay', (t) async {
      var clock = DateTime(2026, 12, 16, 23, 59, 58);
      var nextDay = 0;
      await t.pumpWidget(
        app(GameResultPanel(success: true, headline: 'Tebrikler!', nextAt: nextAt, clock: () => clock, onNextDay: () => nextDay++)),
      );
      expect(find.text('Yeni bulmaca 00:00:02 sonra'), findsOneWidget);
      clock = clock.add(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Yeni bulmaca 00:00:01 sonra'), findsOneWidget);
      expect(nextDay, 0);
      clock = clock.add(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      expect(nextDay, 1);
    });

    testWidgets('sınırsız oyun (nextAt de now da yok): geri sayım çizilmez, boşluğu kalmaz', (t) async {
      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Rekor', game: Game(id: GameIds.speedTap, title: 'x'))));
      expect(find.byType(NextPuzzleCountdown), findsNothing);
      expect(t.widget<Column>(inPanel(find.byType(Column)).first).children, hasLength(3));
    });

    testWidgets('yalnız nextAt ya da yalnız now verilirse çizilmez', (t) async {
      await t.pumpWidget(app(GameResultPanel(success: true, headline: 'Tebrikler!', nextAt: nextAt)));
      expect(find.byType(NextPuzzleCountdown), findsNothing);
      await t.pumpWidget(app(GameResultPanel(success: true, headline: 'Tebrikler!', now: now)));
      expect(find.byType(NextPuzzleCountdown), findsNothing);
    });
  });

  for (final (name, locale) in frameLocales) {
    testWidgets('320 px, yazı 2.0, $name: dolu sonuç ekranı taşmaz', (t) async {
      setScreen(t, const Size(320, 568));
      await t.pumpWidget(
        frameTestApp(
          Builder(
            builder: (c) {
              final l = c.l10n;
              return GameScaffold(
                title: l.gameNameGroups,
                subtitle: '16.12.2026',
                onHelp: () {},
                body: GameResultPanel(
                  success: false,
                  headline: l.gameFrameTryTomorrow,
                  caption: l.gameGroupsLostBody,
                  stats: [
                    GameStat.time(label: l.gameFrameStatTime, value: const Duration(minutes: 12, seconds: 5)),
                    GameStat(label: l.gameFrameStatMoves, value: '128', countTo: 128),
                    GameStat(label: l.gameFrameStatCorrect, value: '12/16'),
                    GameStat(label: l.gameFrameStatMistakes, value: '4', countTo: 4),
                  ],
                  preview: GameSurface(padding: const EdgeInsets.all(12), child: Text(l.gameGroupsLostTitle)),
                  next: AppButton(label: l.gameNameOlder, onPressed: () {}),
                  shareText: 'paylaşım',
                  game: game,
                  result: const GameScoreResult(alreadyClaimed: true),
                  nextAt: nextAt,
                  now: now,
                ),
              );
            },
          ),
          locale: locale,
          scale: 2,
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(find.byType(NextPuzzleCountdown), 200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}

import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

/// Sonuç panelinin görünümü: madalya, vurgu hapı, istatistik ızgarası (parçaların sırası ve boşlukları
/// game_result_panel_test.dart'ta).
void main() {
  Widget app(Widget panel, {bool reduce = false}) => frameTestApp(
    GameScaffold(title: 'Dörtlü Bul', body: panel),
    reduceMotion: reduce,
  );

  Finder inPanel(Finder f) => find.descendant(of: find.byType(GameResultPanel), matching: f);

  group('madalya ve vurgu', () {
    testWidgets('kazanınca kupa, kaybedince maskot; badgeIcon ikisinde de ikonu değiştirir', (t) async {
      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!')));
      await t.pumpAndSettle();
      expect(inPanel(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.trophy)), findsOneWidget);
      expect(inPanel(find.byType(Mascot)), findsNothing);

      await t.pumpWidget(app(const GameResultPanel(success: false, headline: 'Yarın yine dene')));
      await t.pumpAndSettle();
      expect(inPanel(find.byType(Mascot)), findsOneWidget);
      expect(inPanel(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.trophy)), findsNothing);

      await t.pumpWidget(app(const GameResultPanel(success: false, headline: 'Bitti', badgeIcon: AppIcons.flame)));
      await t.pumpAndSettle();
      expect(inPanel(find.byType(Mascot)), findsNothing);
      expect(inPanel(find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.flame)), findsOneWidget);
    });

    testWidgets('highlight: madalya ile başlık arasında hap; verilmezse yok', (t) async {
      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', highlight: 'Yeni rekor!')));
      await t.pumpAndSettle();
      expect(find.text('Yeni rekor!'), findsOneWidget);
      expect(t.getCenter(find.text('Yeni rekor!')).dy, lessThan(t.getCenter(find.text('Tebrikler!')).dy));
      expect(t.widget<Column>(inPanel(find.byType(Column)).first).children, hasLength(5));

      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', highlight: '')));
      await t.pumpAndSettle();
      expect(t.widget<Column>(inPanel(find.byType(Column)).first).children, hasLength(3));
    });

    testWidgets('kazanma ışığı bir kez yayılır ve biter (döngü yok)', (t) async {
      await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', highlight: 'Kusursuz!')));
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3),
      );
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('istatistik kutucukları: 4 tanesi 2+2, 3 tanesi geniş ekranda yan yana', (t) async {
    setScreen(t, const Size(390, 900));
    const four = [
      GameStat(label: 'A', value: '1'),
      GameStat(label: 'B', value: '2', icon: AppIcons.clock),
      GameStat(label: 'C', value: '3'),
      GameStat(label: 'D', value: '4'),
    ];
    await t.pumpWidget(app(const GameResultPanel(success: true, headline: 'Tebrikler!', stats: four)));
    await t.pumpAndSettle();
    double y(String s) => t.getCenter(find.text(s)).dy;
    expect(y('A'), y('B'));
    expect(y('C'), greaterThan(y('A')));
    expect(y('C'), y('D'));
    expect(inPanel(find.byType(GameSurface)), findsNWidgets(4));
    // Bir satırdaki kutucuklar eşit yükseklikte (ikonlu olan da).
    final tiles = t.widgetList<GameSurface>(inPanel(find.byType(GameSurface))).toList();
    expect(t.getSize(find.byWidget(tiles[0])).height, t.getSize(find.byWidget(tiles[1])).height);

    await t.pumpWidget(app(GameResultPanel(success: true, headline: 'Tebrikler!', stats: four.sublist(0, 3))));
    await t.pumpAndSettle();
    expect(y('A'), y('C'));
  });

  testWidgets('hareketi azalt: sayılar ve rozet hemen son hâlinde', (t) async {
    await t.pumpWidget(
      app(
        const GameResultPanel(
          success: false,
          headline: 'Yarın yine dene',
          stats: [GameStat(label: 'Seri', value: '7', countTo: 7)],
        ),
        reduce: true,
      ),
    );
    expect(find.text('7'), findsOneWidget);
    expect(inPanel(find.byType(ScaleTransition)), findsNothing);
    expect(inPanel(find.byType(FadeTransition)), findsNothing);
    expect(t.hasRunningAnimations, isFalse);

    // Kazanınca da: ışık halkası ve yıldızlar hareketsiz.
    await t.pumpWidget(
      app(
        const GameResultPanel(
          success: true,
          headline: 'Tebrikler!',
          highlight: 'Yeni rekor!',
          stats: [GameStat(label: 'Seri', value: '7', countTo: 7)],
        ),
        reduce: true,
      ),
    );
    expect(inPanel(find.byType(ScaleTransition)), findsNothing);
    expect(find.text('Yeni rekor!'), findsOneWidget);
    expect(t.hasRunningAnimations, isFalse);
  });

  for (final (name, size, dark) in [
    ('640×360 yatay koyu', const Size(640, 360), true),
    ('360×640 koyu', const Size(360, 640), true),
  ]) {
    testWidgets('$name, yazı 2.0: madalya, vurgu, ızgara, puan, sayaç taşmaz', (t) async {
      setScreen(t, size);
      await t.pumpWidget(
        frameTestApp(
          Builder(
            builder: (c) {
              final l = c.l10n;
              return GameScaffold(
                title: l.gameNameSudoku,
                subtitle: '16.12.2026',
                onHelp: () {},
                celebration: const SizedBox.expand(),
                body: GameResultPanel(
                  success: true,
                  headline: l.gameFrameWon,
                  highlight: l.gameFrameStatBest,
                  caption: l.gameGroupsLostBody,
                  stats: [
                    GameStat.time(
                      label: l.gameFrameStatTime,
                      value: const Duration(minutes: 12, seconds: 5),
                      icon: AppIcons.clock,
                    ),
                    GameStat(label: l.gameFrameStatMoves, value: '128', countTo: 128),
                    GameStat(label: l.gameFrameStatMistakes, value: '4', countTo: 4),
                  ],
                  next: AppButton(label: l.gameNameOlder, onPressed: () {}),
                  shareText: 'paylaşım',
                  game: const Game(id: GameIds.sudoku, title: 'Mini Sudoku', reward: 20),
                  result: const GameScoreResult(awarded: 20),
                  nextAt: DateTime(2026, 12, 17),
                  now: DateTime(2026, 12, 16, 23),
                ),
              );
            },
          ),
          dark: dark,
          scale: 2,
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(find.text('+20 BUAN'), 200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}

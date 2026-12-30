import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_next_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

void main() {
  const a = SizedBox(key: Key('a'), height: 30);
  const b = SizedBox(key: Key('b'), height: 40);
  final aBox = find.byKey(const Key('a'));
  final bBox = find.byKey(const Key('b'));
  final column = find.byType(GameGapColumn);

  Future<void> pump(WidgetTester t, List<Widget> children, {double top = 0}) => t.pumpWidget(
    frameTestApp(
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 200,
          child: GameGapColumn(top: top, spacing: 10, children: children),
        ),
      ),
    ),
  );

  testWidgets('görünür parçalar arasında spacing, ilkinin üstünde top; parçalar tam genişlik', (t) async {
    await pump(t, [a, b], top: 20);
    expect(t.getRect(aBox).top - t.getRect(column).top, 20);
    expect(t.getRect(bBox).top - t.getRect(aBox).bottom, 10);
    expect(t.getSize(column).height, 20 + 30 + 10 + 40);
    expect(t.getSize(aBox).width, 200);
  });

  testWidgets('yüksekliği 0 parça boşluğuyla düşer', (t) async {
    await pump(t, [const SizedBox.shrink(), b]);
    expect(t.getRect(bBox).top, t.getRect(column).top, reason: 'gizli ilk parçanın altındaki boşluk yok');
    expect(t.getSize(column).height, 40);

    await pump(t, [a, const SizedBox.shrink(), b]);
    expect(t.getRect(bBox).top - t.getRect(aBox).bottom, 10, reason: 'aradaki gizli parça boşluğu ikilemez');

    await pump(t, [const SizedBox.shrink(), const SizedBox.shrink()], top: 20);
    expect(t.getSize(column).height, 0, reason: 'hiçbiri görünmezse top da yok');
  });

  testWidgets('sonuç panelinin next\'inde: sıradaki oyun düğmesi gizliyken alttaki düğme önizlemenin tam 20 px altında', (t) async {
    await t.pumpWidget(
      frameTestApp(
        const GameScaffold(
          title: 'Nerede Bu?',
          body: GameResultPanel(
            success: true,
            headline: 'Tebrikler!',
            preview: SizedBox(key: Key('preview'), height: 40),
            // Günlük kayıt DI'da yok: GameNextButton gerçek oyunlardaki gibi SizedBox.shrink çizer.
            next: GameGapColumn(
              spacing: 10,
              children: [
                GameNextButton(gameId: GameIds.whereIsIt),
                b,
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(GameNextButton), findsOneWidget);
    expect(t.getRect(bBox).top - t.getRect(find.byKey(const Key('preview'))).bottom, 20);
  });
}

import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'frame_test_app.dart';

void main() {
  testWidgets('"?" düğmesi yalnız onHelp verilince çıkar ve onHelp\'i çağırır', (t) async {
    await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Dörtlü Bul', body: Text('gövde'))));
    expect(find.text('Dörtlü Bul'), findsOneWidget);
    expect(find.bySemanticsLabel('Nasıl oynanır?'), findsNothing);

    var help = 0;
    await t.pumpWidget(frameTestApp(GameScaffold(title: 'Dörtlü Bul', onHelp: () => help++, body: const Text('gövde'))));
    expect(find.bySemanticsLabel('Nasıl oynanır?'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pumpAndSettle();
    expect(help, 1);
  });

  testWidgets('alt başlık, ek düğmeler ve alt şerit çizilir; geri düğmesi onBack\'i çağırır', (t) async {
    var back = 0;
    await t.pumpWidget(
      frameTestApp(
        GameScaffold(
          title: 'Bursa Yapbozu',
          subtitle: '16 Aralık',
          onBack: () => back++,
          actions: [AppIconButton(icon: AppIcons.refresh, semanticLabel: 'Karıştır', onPressed: () {})],
          body: const Text('gövde'),
          bottomBar: AppButton(label: 'Kontrol et', onPressed: () {}),
        ),
      ),
    );
    expect(find.text('16 Aralık'), findsOneWidget);
    expect(find.bySemanticsLabel('Karıştır'), findsOneWidget);
    expect(find.text('Kontrol et'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Geri'));
    await t.pumpAndSettle();
    expect(back, 1);
  });

  testWidgets('tablette gövde maxWidth genişlikte ve ortada', (t) async {
    setScreen(t, const Size(1000, 800));
    const k = ValueKey('içerik');
    await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', body: SizedBox(key: k, height: 40))));
    expect(t.getSize(find.byKey(k)).width, 520);
    expect(t.getTopLeft(find.byKey(k)).dx, (1000 - 520) / 2);

    // Kaydırmasız gövde kalan alanı (en çok maxWidth genişlikte) tam doldurur.
    await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', scrollable: false, maxWidth: 400, body: SizedBox.expand(key: k))));
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(k)).width, 400);
    expect(t.getSize(find.byKey(k)).height, greaterThan(600));
  });

  testWidgets('telefonda gövde ekran kenarından 20 px içeride', (t) async {
    setScreen(t, const Size(360, 640));
    const k = ValueKey('içerik');
    await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', body: SizedBox(key: k, height: 40))));
    expect(t.getSize(find.byKey(k)).width, 320);
    expect(t.getTopLeft(find.byKey(k)).dx, 20);
  });

  group('gövde değişimi (oyun → sonuç)', () {
    Widget app(String which, {bool reduce = false}) => frameTestApp(
      GameScaffold(
        title: 'Oyun',
        body: which == 'oyun' ? const Text('oyun', key: ValueKey('oyun')) : const Text('sonuç', key: ValueKey('sonuç')),
      ),
      reduceMotion: reduce,
    );

    testWidgets('yumuşak geçiş: bir an ikisi birden, süre sonunda yalnız yenisi', (t) async {
      await t.pumpWidget(app('oyun'));
      await t.pumpWidget(app('sonuç'));
      await t.pump(const Duration(milliseconds: 60));
      expect(find.text('oyun'), findsOneWidget);
      expect(find.text('sonuç'), findsOneWidget);
      final mid = t.widget<FadeTransition>(find.ancestor(of: find.text('sonuç'), matching: find.byType(FadeTransition)).first);
      expect(mid.opacity.value, inExclusiveRange(0, 1));
      await t.pump(GameScaffold.switchDuration);
      expect(find.text('oyun'), findsNothing);
      expect(find.text('sonuç'), findsOneWidget);
    });

    testWidgets('hareketi azalt: yeni gövde hemen, eskisi hemen gider', (t) async {
      await t.pumpWidget(app('oyun', reduce: true));
      await t.pumpWidget(app('sonuç', reduce: true));
      expect(find.text('oyun'), findsNothing);
      expect(find.text('sonuç'), findsOneWidget);
    });
  });

  for (final (name, locale) in frameLocales) {
    testWidgets('320 px, yazı 2.0, $name: taşma yok', (t) async {
      setScreen(t, const Size(320, 568));
      await t.pumpWidget(
        frameTestApp(
          Builder(
            builder: (c) => GameScaffold(
              title: c.l10n.gameNameOlder,
              subtitle: '16.12.2026',
              onHelp: () {},
              actions: [AppIconButton(icon: AppIcons.refresh, semanticLabel: 'x', onPressed: () {})],
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final tone in GameSurfaceTone.values) ...[
                    GameSurface(tone: tone, padding: const EdgeInsets.all(12), child: Text(c.l10n.gameFrameStatMistakes)),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
              bottomBar: AppButton(label: c.l10n.gameGroupsSubmit, onPressed: () {}),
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
}

import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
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

    testWidgets('README tarifi: dokunuşla gelen değişim iki pump(switchSettle) ile biter', (t) async {
      final finished = ValueNotifier(false);
      addTearDown(finished.dispose);
      await t.pumpWidget(
        frameTestApp(
          ValueListenableBuilder<bool>(
            valueListenable: finished,
            builder: (_, done, _) => GameScaffold(
              title: 'Oyun',
              body: done
                  ? const Text('sonuç', key: ValueKey('sonuç'))
                  : TextButton(key: const ValueKey('oyun'), onPressed: () => finished.value = true, child: const Text('bitir')),
            ),
          ),
        ),
      );
      await t.tap(find.text('bitir'));
      await t.pump(GameScaffold.switchSettle);
      expect(find.text('bitir'), findsOneWidget, reason: 'tek pump: geçiş bu karede başladı');
      await t.pump(GameScaffold.switchSettle);
      expect(find.text('bitir'), findsNothing);
      expect(find.text('sonuç'), findsOneWidget);
      expect(GameScaffold.switchSettle, greaterThan(GameScaffold.switchDuration));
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

  group('üst şerit ve zemin', () {
    GameTopBar bar(WidgetTester t) => t.widget<GameTopBar>(find.byType(GameTopBar));

    testWidgets('gövde kaydırılınca şerit yüzey rengini alır, en üste dönünce bırakır; yeni gövde en üstten', (t) async {
      setScreen(t, const Size(360, 640));
      Widget app(String which) => frameTestApp(
        GameScaffold(
          title: 'Oyun',
          body: which == 'oyun'
              ? const SizedBox(key: ValueKey('oyun'), height: 2000)
              : const SizedBox(key: ValueKey('sonuç'), height: 2000),
        ),
      );
      await t.pumpWidget(app('oyun'));
      expect(bar(t).raised, isFalse);
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
      await t.pumpAndSettle();
      expect(bar(t).raised, isTrue);
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, 600));
      await t.pumpAndSettle();
      expect(bar(t).raised, isFalse);

      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
      await t.pumpAndSettle();
      await t.pumpWidget(app('sonuç'));
      expect(bar(t).raised, isFalse);
      await t.pumpAndSettle();
    });

    testWidgets('yatay kaydırma (oyunun kendi listesi) şeridi değiştirmez', (t) async {
      await t.pumpWidget(
        frameTestApp(
          GameScaffold(
            title: 'Oyun',
            scrollable: false,
            body: ListView(scrollDirection: Axis.horizontal, children: [for (var i = 0; i < 20; i++) const SizedBox(width: 100)]),
          ),
        ),
      );
      await t.drag(find.byType(ListView), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(bar(t).raised, isFalse);
    });

    testWidgets('zemin süsü (blob + ışık) yalnız hareket açıkken ve decorated iken', (t) async {
      Finder blob() => find.byType(Blob);
      await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', body: Text('gövde'))));
      expect(blob(), findsOneWidget);
      await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', body: Text('gövde')), reduceMotion: true));
      expect(blob(), findsNothing);
      await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', decorated: false, body: Text('gövde'))));
      expect(blob(), findsNothing);
    });

    testWidgets('accent zeminin rengini verir', (t) async {
      await t.pumpWidget(frameTestApp(const GameScaffold(title: 'Oyun', accent: Colors.pink, body: Text('gövde'))));
      expect(t.widget<Blob>(find.byType(Blob)).color, Colors.pink);
    });

    testWidgets('GameBarButton: 48 px, ekran okuyucu adı; toggled açık / kapalı der', (t) async {
      final handle = t.ensureSemantics();
      var taps = 0;
      await t.pumpWidget(
        frameTestApp(
          GameScaffold(
            title: 'Oyun',
            actions: [GameBarButton(icon: AppIcons.refresh, semanticLabel: 'Karıştır', toggled: true, onPressed: () => taps++)],
            body: const Text('gövde'),
          ),
        ),
      );
      expect(find.byType(GameBarButton), findsNWidgets(2), reason: 'geri + ek düğme');
      expect(t.getSize(find.byType(GameBarButton).last), const Size(AppSpacing.minTouch, AppSpacing.minTouch));
      expect(t.getSemantics(find.bySemanticsLabel('Karıştır')), containsSemantics(label: 'Karıştır', isToggled: true, hasTapAction: true));
      await t.tap(find.bySemanticsLabel('Karıştır'));
      await t.pumpAndSettle();
      expect(taps, 1);
      handle.dispose();
    });
  });

  testWidgets('640×360 yatay, yazı 2.0: şerit + alt şerit + gövde taşmaz', (t) async {
    setScreen(t, const Size(640, 360));
    await t.pumpWidget(
      frameTestApp(
        Builder(
          builder: (c) => GameScaffold(
            title: c.l10n.gameNameOlder,
            subtitle: '16.12.2026',
            onHelp: () {},
            body: const SizedBox(height: 600),
            bottomBar: AppButton(label: c.l10n.gameGroupsSubmit, onPressed: () {}),
          ),
        ),
        scale: 2,
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('yazı 2.0: başlık tek satır (şeritte ölçek en çok 1,5, sığmazsa küçülür); ekran okuyucu tam adı okur', (t) async {
    setScreen(t, const Size(360, 640));
    final handle = t.ensureSemantics();
    await t.pumpWidget(frameTestApp(GameScaffold(title: 'Hangisi Daha Eski? Uzun Ad', onHelp: () {}, body: const Text('gövde')), scale: 2));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final title = find.text('Hangisi Daha Eski? Uzun Ad');
    expect(t.widget<Text>(title).maxLines, 1);
    // Tek satır: yüksekliği 22 × 1,5 × 1,15 satır yüksekliğini aşmaz.
    expect(t.getSize(title).height, lessThanOrEqualTo(22 * 1.5 * 1.15 + 1));
    expect(t.getRect(title).right, lessThanOrEqualTo(360));
    expect(find.bySemanticsLabel('Hangisi Daha Eski? Uzun Ad'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('celebration içeriğin arkasında, overlay her şeyin üstünde; ikisi de dokunuşu engellemez', (t) async {
    var taps = 0;
    await t.pumpWidget(
      frameTestApp(
        GameScaffold(
          title: 'Oyun',
          celebration: const ColoredBox(key: ValueKey('konfeti'), color: Colors.pink),
          overlay: const IgnorePointer(child: SizedBox.expand(key: ValueKey('perde'))),
          body: TextButton(onPressed: () => taps++, child: const Text('dokun')),
        ),
      ),
    );
    final stack = t.widget<Stack>(find.descendant(of: find.byType(Scaffold), matching: find.byType(Stack)).first);
    int indexOf(Key k) => stack.children.indexWhere((c) => find.descendant(of: find.byWidget(c), matching: find.byKey(k)).evaluate().isNotEmpty);
    final content = stack.children.indexWhere((c) => find.descendant(of: find.byWidget(c), matching: find.byType(GameTopBar)).evaluate().isNotEmpty);
    expect(indexOf(const ValueKey('konfeti')), lessThan(content));
    expect(indexOf(const ValueKey('perde')), greaterThan(content));
    await t.tap(find.text('dokun'));
    expect(taps, 1);
  });
}

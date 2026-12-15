import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/app_icons.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/deal_art.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/deal_art_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fırsat görselinin canlı sahnesi: her kategori efekti, her yerleşimde ve döngünün her anında
/// hatasız çizilir; "hareketi azalt"ta döngü durur.
void main() {
  const categories = [
    'ULASIM', 'EGLENCE', 'YEMEK', 'KITAP', 'EGITIM', 'SPOR', //
    'TEKNOLOJI', 'GUZELLIK', 'SAGLIK', 'ALISVERIS', 'TURIZM', 'bilinmeyen',
  ];
  const sizes = {DealArtLayout.card: Size(353, 121), DealArtLayout.compact: Size(262, 90), DealArtLayout.banner: Size(393, 225)};

  Widget app(Widget child, {bool dark = false, bool reduce = false}) => MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
    home: Builder(
      builder: (c) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  );

  test('kategori kimliği canlı (ULASIM) ve örnek (cat-ulasim) biçiminde aynı sahneyi seçer', () {
    expect(dealMotif('ULASIM'), dealMotif('cat-ulasim'));
    expect(dealMotif('ULASIM').$2, DealFx.road);
    expect(dealMotif('cat-alisveris'), (AppIcons.bag, DealFx.rise));
    expect(dealMotif('').$2, DealFx.sparkle);
  });

  test('çıkartma sağ altta ve küçük; ana sayfa kartında en sağ altta, kupon çerçevesinin içinde', () {
    for (final MapEntry(key: layout, value: size) in sizes.entries) {
      final g = DealGeo(size, layout);
      final box = Rect.fromCircle(center: g.c, radius: g.r);
      expect(box.right, size.width - layout.inset.dx, reason: '$layout');
      expect(box.bottom, size.height - layout.inset.dy, reason: '$layout');
      expect(g.c.dx, greaterThan(size.width * .6), reason: '$layout');
      expect(g.r * 2, lessThan(size.height * .35), reason: '$layout');
    }
    // home_deals: logo karosu yok; çıkartma sağ kenara yakın ama kesik çizgili çerçevenin (7·s) içinde.
    final home = DealGeo(const Size(262, 90), DealArtLayout.compact);
    expect(home.c.dx + home.r, greaterThanOrEqualTo(262 - 14));
    expect(home.c.dx + home.r, lessThan(262 - 7 * home.s));
    expect(home.c.dy + home.r, lessThan(90 - 7 * home.s));
  });

  test('kupon: iki kenarın ortasında bilet çentiği var, köşeler ve orta dolu', () {
    for (final MapEntry(key: layout, value: size) in sizes.entries) {
      final clip = DealTicketClipper(layout).getClip(size);
      final r = DealTicketClipper.notchRadius(size, layout);
      // Detay banner'ının altını sayfa örter: çentik görünen alanın ortasında.
      final y = (size.height - layout.cover) / 2;
      expect(r, inInclusiveRange(6, 14), reason: '$layout');
      expect(clip.contains(Offset(r / 2, y)), isFalse, reason: '$layout sol çentik');
      expect(clip.contains(Offset(size.width - r / 2, y)), isFalse, reason: '$layout sağ çentik');
      expect(clip.contains(Offset(r * 1.5, y)), isTrue, reason: '$layout');
      expect(clip.contains(const Offset(2, 2)), isTrue, reason: '$layout');
      expect(clip.contains(size.center(Offset.zero)), isTrue, reason: '$layout');
    }
  });

  testWidgets('her efekt, her yerleşimde ve döngünün her anında hatasız çizilir', (tester) async {
    for (final dark in [false, true]) {
      for (final MapEntry(key: layout, value: size) in sizes.entries) {
        for (final (i, category) in categories.indexed) {
          await tester.pumpWidget(
            app(
              SizedBox.fromSize(
                size: size,
                child: DealArt(
                  key: ValueKey('$dark$layout$category'),
                  tone: i % 6 + 1,
                  category: category,
                  label: const ['%25', '1+1', '10 TL', '', '%40 indirim'][i % 5],
                  seed: 'opp-$category',
                  layout: layout,
                ),
              ),
              dark: dark,
            ),
          );
          // 6 sn'lik döngü 0,25 sn adımlarla: parlama ve uçuş gibi yalnız döngünün bir diliminde çizilenler de.
          for (var f = 0; f < 25; f++) {
            await tester.pump(const Duration(milliseconds: 250));
          }
          expect(tester.takeException(), isNull, reason: '$category · $layout · ${dark ? 'koyu' : 'açık'}');
        }
      }
    }
  });

  testWidgets('hareketi azalt: sahne tek karede durur', (tester) async {
    await tester.pumpWidget(
      app(
        const SizedBox(
          width: 353,
          height: 121,
          child: DealArt(tone: 1, category: 'EGLENCE', label: '%25'),
        ),
        reduce: true,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });
}

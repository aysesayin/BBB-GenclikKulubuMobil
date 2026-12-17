import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/data/landmarks.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/widgets/landmark_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Yapı çizimleri: her tür (yeni köprü, hamam, kilise, kamu binası dahil) iki temada ve üç renk çeşidinde hatasız
/// çözülür; yeni türlerin kendi ikonu ve sahnesi var; kart çizimi ekranda hatasız kurulur (duman testi).
void main() {
  const added = [LandmarkKind.bridge, LandmarkKind.bath, LandmarkKind.church, LandmarkKind.civic];

  for (final (name, p) in [('açık', AppPalette.light), ('koyu', AppPalette.dark)]) {
    test('$name tema: her türün sahnesi çözülür (300×100)', () async {
      for (final kind in LandmarkKind.values) {
        for (var v = 0; v < 3; v++) {
          final info = await vg.loadPicture(SvgStringLoader(landmarkScene(p, kind, variant: v)), null);
          expect(info.size.width, 300, reason: '$kind/$v');
          expect(info.size.height, 100, reason: '$kind/$v');
          info.picture.dispose();
        }
      }
    });
  }

  test('yeni türlerin ikonu ve sahnesi kendine özgü', () async {
    final icons = {for (final k in LandmarkKind.values) landmarkIcon(k)};
    for (final k in added) {
      final icon = landmarkIcon(k);
      expect(icon, isNotEmpty);
      final info = await vg.loadPicture(SvgStringLoader('<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
          '<path d="$icon" fill="none" stroke="#000"/></svg>'), null);
      info.picture.dispose();
    }
    // culture ve museum aynı ikonu paylaşır; yeniler kimseyle paylaşmaz.
    expect(icons, hasLength(LandmarkKind.values.length - 1));
    final scenes = {for (final k in LandmarkKind.values) landmarkScene(AppPalette.light, k)};
    expect(scenes, hasLength(LandmarkKind.values.length));
  });

  testWidgets('yeni türlerin kart çizimi ekranda hatasız kurulur', (tester) async {
    for (final kind in added) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [AppPalette.light]),
          home: Center(child: SizedBox(width: 300, height: 100, child: LandmarkArt(kind: kind, variant: 1))),
        ),
      );
      await tester.pump();
      expect(find.byType(LandmarkArt), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$kind');
    }
  });
}

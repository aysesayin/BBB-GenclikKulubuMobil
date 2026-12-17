import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bbb_genclik_kulubu_app/features/games/puzzle/data/puzzle_scenes.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Yapboz çizimleri: flutter_svg ile hatasız çözülür, kare; 3×3 ve 4×4 bölündüğünde her parça ayırt edilir (düz renk
/// parça yok, birbirine çok benzeyen iki parça yok).
void main() {
  const side = 240;

  Future<Uint8List> raster(String svg) async {
    final info = await vg.loadPicture(SvgStringLoader(svg), null);
    expect(info.size.width, greaterThan(0));
    expect(info.size.width, info.size.height, reason: 'kare');
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..scale(side / info.size.width)
      ..drawPicture(info.picture);
    final image = await recorder.endRecording().toImage(side, side);
    final bytes = await image.toByteData();
    image.dispose();
    info.picture.dispose();
    return bytes!.buffer.asUint8List();
  }

  /// [n]×[n] parçanın pikselleri (RGB), satır satır.
  List<List<int>> tiles(Uint8List rgba, int n) {
    final t = side ~/ n;
    return [
      for (var r = 0; r < n; r++)
        for (var c = 0; c < n; c++)
          [
            for (var y = r * t; y < (r + 1) * t; y++)
              for (var x = c * t; x < (c + 1) * t; x++)
                for (var k = 0; k < 3; k++) rgba[(y * side + x) * 4 + k],
          ],
    ];
  }

  /// Parçanın baskın renginden ayrılan piksellerin oranı (düz renk parça ≈ 0).
  double detail(List<int> px) {
    final counts = <int, int>{};
    for (var i = 0; i < px.length; i += 3) {
      final key = (px[i] >> 4) << 8 | (px[i + 1] >> 4) << 4 | px[i + 2] >> 4;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final dominant = counts.values.reduce((a, b) => a > b ? a : b);
    return 1 - dominant / (px.length / 3);
  }

  /// İki parçanın piksel piksel ortalama farkı (0–255).
  double distance(List<int> a, List<int> b) {
    var sum = 0;
    for (var i = 0; i < a.length; i++) {
      sum += (a[i] - b[i]).abs();
    }
    return sum / a.length;
  }

  test('güne göre çizim sırayla değişir', () {
    expect(PuzzleScene.ofDay(0), PuzzleScene.mountain);
    expect(PuzzleScene.ofDay(1), PuzzleScene.city);
    expect(PuzzleScene.ofDay(2), PuzzleScene.mountain);
  });

  for (final scene in PuzzleScene.values) {
    testWidgets('${scene.name}: çözülür; 3×3 ve 4×4 her parça ayırt edilir', (t) async {
      await t.runAsync(() async {
        final rgba = await raster(scene.svg);
        for (final n in [3, 4]) {
          final ts = tiles(rgba, n);
          for (var i = 0; i < ts.length; i++) {
            expect(detail(ts[i]), greaterThanOrEqualTo(.1), reason: '${n}x$n parça $i neredeyse düz renk');
          }
          for (var i = 0; i < ts.length; i++) {
            for (var j = i + 1; j < ts.length; j++) {
              expect(distance(ts[i], ts[j]), greaterThanOrEqualTo(8), reason: '${n}x$n parça $i ile $j çok benzer');
            }
          }
        }
      });
    });
  }
}

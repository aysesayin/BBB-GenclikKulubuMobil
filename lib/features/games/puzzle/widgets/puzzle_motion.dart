import 'package:flutter/animation.dart';

/// Bursa Yapbozu'nun hareket süreleri ve tahta ölçüleri.
abstract final class PuzzleMotion {
  /// İki parçanın kayarak yer değiştirmesi.
  static const slide = Duration(milliseconds: 220);

  /// Seçilen / sürüklenen parçanın kalkması, hedefin çökmesi.
  static const lift = Duration(milliseconds: 160);

  /// "Göz at" resminin belirip kaybolması.
  static const peek = Duration(milliseconds: 160);

  /// Doğru yere oturma: önce kayma süresi beklenir, sonra kısa parıltı; en sonda "yerinde" işareti belirir.
  static const settle = Duration(milliseconds: 560);
  static const settleGlowFrom = .39; // ≈ 220 ms

  /// Çözüm: son kayma ve parıltı, aralıkların kapanması (≈ 480–780 ms), ardından bütün resim; toplam 1,5 sn.
  static const reveal = Duration(milliseconds: 1500);

  /// Aralıkların kapanması (çözüm gösterisinin parçası).
  static const revealClose = Interval(.32, .52, curve: Curves.easeInOutCubic);

  /// Aralıklar kapanınca bütün resim üste biner: kesirli piksel sınırlarındaki kılcal çizgiler de kaybolur.
  static const revealWhole = Interval(.5, .58);

  /// Parçalar arası ve kenardaki ince aralık; tahta ve parça köşeleri.
  static const gap = 4.0;
  static const boardRadius = 18.0;
  static const pieceRadius = 8.0;

  /// Tahtayı saran tepsinin kenar payı.
  static const trayPadding = 6.0;
}

/// Göz (Göz at) ve iki ok (yer değiştirme) çizgi ikonları, 24×24.
const puzzleEyeIcon =
    'M2 12C4.5 7.5 8 5 12 5s7.5 2.5 10 7c-2.5 4.5-6 7-10 7S4.5 16.5 2 12zM12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6z';
const puzzleSwapIcon = 'M7 4 3 8l4 4M3 8h14M17 12l4 4-4 4M21 16H7';

/// Hamle: dönen iki ok.
const puzzleMovesIcon = 'M4 12a8 8 0 0 1 14-5.3M18 3v4h-4M20 12a8 8 0 0 1-14 5.3M6 21v-4h4';

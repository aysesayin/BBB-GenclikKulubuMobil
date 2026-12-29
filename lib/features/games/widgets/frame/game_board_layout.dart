import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Kare tahtalı oyunun yerleşimi (2048, Satranç): dikeyde [top], tahta ve [bottom] alt alta, ortalanmış; yatayda tahta solda ekran
/// yüksekliğinde, ötekiler sağda. Sığmazsa (kısa ekran, büyük yazı) dikeyde gövde, yatayda yalnız sağ sütun kayar;
/// taşma olmaz. `GameScaffold(scrollable: false)` içinde kullanılır.
class GameBoardLayout extends StatelessWidget {
  const GameBoardLayout({super.key, required this.board, required this.top, required this.bottom, this.gap = 14});

  /// Verilen kareyi dolduran tahta.
  final Widget board;
  final Widget top, bottom;

  /// Parçaların arası.
  final double gap;

  /// Yatay düzende sağ sütunun en küçük genişliği.
  static const _sideColumn = 200.0;

  /// Tahtanın en küçük kenarı.
  static const _minBoard = 200.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final parts = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          SizedBox(height: gap),
          bottom,
        ],
      );
      if (c.maxWidth > c.maxHeight * 1.15 && c.maxWidth - c.maxHeight >= _sideColumn - 40) {
        final side = math.min(c.maxHeight, c.maxWidth - 16 - _sideColumn);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(dimension: side, child: board),
            const SizedBox(width: 16),
            Expanded(child: SingleChildScrollView(child: parts)),
          ],
        );
      }
      // Çok kısa ekranda tahta görünen alana sığar: çevresinde kaydırılacak yer kalır.
      final side = math.min(c.maxWidth, math.max(_minBoard, c.maxHeight - 48));
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              top,
              SizedBox(height: gap),
              Center(
                child: SizedBox.square(dimension: side, child: board),
              ),
              SizedBox(height: gap),
              bottom,
            ],
          ),
        ),
      );
    },
  );
}

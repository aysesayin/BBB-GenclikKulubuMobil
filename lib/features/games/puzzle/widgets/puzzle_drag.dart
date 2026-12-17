import 'package:flutter/gestures.dart';

/// Parça sürükleme: kaydırma payı dokunma payı kadar (varsayılan kaydırmanın iki katı; parça parmağa geç yetişirdi).
/// Yalnız oynanabilir parçanın üstünde başlar; başka yerde (yerindeki parça, bitmiş oyun) gövdenin kaydırması çalışır.
class PuzzlePieceDrag extends PanGestureRecognizer {
  PuzzlePieceDrag({required this.canStart});

  /// Dokunulan nokta (tahtaya göre) sürüklenebilir parçanın üstünde mi.
  final bool Function(Offset local) canStart;

  @override
  bool isPointerAllowed(PointerEvent event) => canStart(event.localPosition) && super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved.abs() > computeHitSlop(pointerDeviceKind, gestureSettings);
}

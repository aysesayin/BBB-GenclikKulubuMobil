import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import '../data/hunt_puzzle.dart';

/// Izgaradaki parmak hareketi: dokunduğu an kazanır (sayfa kaydırması ızgarada başlamaz, dikey çekiş de seçimdir) ve
/// yalnız ilk parmağı izler. Kaldırmadan bırakılan dokunuş da buradan gelir ([onUp]); ekran okuyucu ve klavye ise
/// hücrenin kendi düğmesinden ([Pressable]) gelir.
class HuntDragRecognizer extends OneSequenceGestureRecognizer {
  HuntDragRecognizer({super.debugOwner});

  void Function(Offset local)? onDown;
  void Function(Offset local)? onMove;
  VoidCallback? onUp;
  VoidCallback? onCancel;

  int? _pointer;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) return;
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    resolve(GestureDisposition.accepted);
    onDown?.call(event.localPosition);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      onMove?.call(event.localPosition);
    } else if (event is PointerUpEvent) {
      onUp?.call();
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      onCancel?.call();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _pointer) {
      onCancel?.call();
      stopTrackingPointer(pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) => _pointer = null;

  @override
  String get debugDescription => 'hunt drag';
}

/// Sürüklemede seçimin son hücresi: başlangıçtan parmağa doğru en yakın sekiz yönden birine oturur (seçim hep düz
/// çizgi), uzunluk parmağın o yöndeki izdüşümüyle yuvarlanır ve ızgarada kalır. Parmak başlangıç hücresindeyse başlangıç.
HuntCell huntSnapEnd(HuntCell start, Offset local, double cell, int size) {
  final dx = local.dx / cell - (start.col + .5);
  final dy = local.dy / cell - (start.row + .5);
  if (dx.abs() < .5 && dy.abs() < .5) return start;
  final octant = (math.atan2(dy, dx) / (math.pi / 4)).round() % 8;
  const dirs = [(0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1)];
  final (dr, dc) = dirs[octant];
  final along = dr == 0 ? dx.abs() : (dc == 0 ? dy.abs() : (dx.abs() + dy.abs()) / 2);
  var steps = along.round();
  bool inside(int s) {
    final r = start.row + dr * s;
    final c = start.col + dc * s;
    return r >= 0 && c >= 0 && r < size && c < size;
  }

  while (steps > 0 && !inside(steps)) {
    steps--;
  }
  return HuntCell(start.row + dr * steps, start.col + dc * steps);
}

/// Izgaradaki konumun hücresi (dışarıdaysa en yakın kenar hücresi).
HuntCell huntCellAt(Offset local, double cell, int size) =>
    HuntCell((local.dy / cell).floor().clamp(0, size - 1), (local.dx / cell).floor().clamp(0, size - 1));

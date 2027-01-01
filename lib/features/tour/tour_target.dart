import 'package:flutter/widgets.dart';

/// Tanıtım turunun ekranda gösterdiği yerler.
enum TourSpot { home, events, opportunities, card, buan, profile }

/// Turun göstereceği öğeyi sarar; öğenin ekrandaki yeri [rectOf] ile okunur. Görünüşü ve davranışı değiştirmez.
/// Aynı yer iki kez çizilirse (ör. geçiş sırasında) son çizilen geçerlidir.
class TourTarget extends StatefulWidget {
  const TourTarget({super.key, required this.spot, required this.child});

  final TourSpot spot;
  final Widget child;

  static final Map<TourSpot, State<TourTarget>> _mounted = {};

  /// [spot] öğesinin bağlamı (kaydırıp görünür yapmak için); çizilmemişse null.
  static BuildContext? contextOf(TourSpot spot) {
    final state = _mounted[spot];
    return state != null && state.mounted ? state.context : null;
  }

  /// [spot] öğesinin ekran koordinatlarındaki kutusu; çizilmemişse ya da görünmeyen bir sekmedeyse null.
  static Rect? rectOf(TourSpot spot) {
    final state = _mounted[spot];
    if (state == null || !state.mounted || !TickerMode.of(state.context)) return null;
    final box = state.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  @override
  void initState() {
    super.initState();
    TourTarget._mounted[widget.spot] = this;
  }

  @override
  void didUpdateWidget(TourTarget old) {
    super.didUpdateWidget(old);
    if (old.spot == widget.spot) return;
    if (TourTarget._mounted[old.spot] == this) TourTarget._mounted.remove(old.spot);
    TourTarget._mounted[widget.spot] = this;
  }

  @override
  void dispose() {
    if (TourTarget._mounted[widget.spot] == this) TourTarget._mounted.remove(widget.spot);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Günlük bulmacada yeni bulmacaya kalan süre (saniyede bir): saat ikonlu kart, süre kalın tabular rakamla. Süre dolunca
/// [onReached] (VM yeni güne geçer).
class NextPuzzleCountdown extends StatefulWidget {
  const NextPuzzleCountdown({super.key, required this.nextAt, required this.now, required this.onReached});

  final DateTime nextAt;
  final DateTime Function() now;
  final VoidCallback onReached;

  @override
  State<NextPuzzleCountdown> createState() => _NextPuzzleCountdownState();
}

class _NextPuzzleCountdownState extends State<NextPuzzleCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!widget.now().isBefore(widget.nextAt)) {
        widget.onReached();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String _fmt(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(s ~/ 3600)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final time = _fmt(widget.nextAt.difference(widget.now()));
    final full = context.l10n.gameNextPuzzleIn(time);
    // Süre metnin içinde kalın ve tabular rakamla (dilden bağımsız: yer tutucunun yeri aranır).
    final at = full.indexOf(time);
    final base = AppTypography.body(15, weight: FontWeight.w700, color: p.mut, height: 1.35);
    final digits = AppTypography.number(17, color: p.ink, height: 1.2);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: p.tealS, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AppIcon(AppIcons.clock, size: 19, color: p.teal, strokeWidth: 2.3),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              at < 0
                  ? TextSpan(text: full)
                  : TextSpan(
                      children: [
                        TextSpan(text: full.substring(0, at)),
                        TextSpan(text: time, style: digits),
                        TextSpan(text: full.substring(at + time.length)),
                      ],
                    ),
              style: base,
            ),
          ),
        ],
      ),
    );
  }
}

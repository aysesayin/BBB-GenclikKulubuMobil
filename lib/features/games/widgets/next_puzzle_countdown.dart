import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Günlük bulmacada yeni bulmacaya kalan süre (saniyede bir). Süre dolunca [onReached] (VM yeni güne geçer).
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          AppIcon(AppIcons.clock, size: 20, color: p.mut),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.gameNextPuzzleIn(_fmt(widget.nextAt.difference(widget.now()))),
              style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

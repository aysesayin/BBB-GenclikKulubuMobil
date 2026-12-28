import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// Haftanın bitmesine kalan, tek birimle: "3 gün kaldı", son gün "5 saat kaldı", son saat "12 dakika kaldı".
class SeasonCountdown extends StatefulWidget {
  const SeasonCountdown({super.key, required this.endsAt, required this.color, this.now});

  final DateTime endsAt;
  final Color color;
  final DateTime Function()? now;

  @override
  State<SeasonCountdown> createState() => _SeasonCountdownState();
}

class _SeasonCountdownState extends State<SeasonCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final left = widget.endsAt.difference(widget.now?.call() ?? DateTime.now());
    final text = switch (left) {
      _ when left.inSeconds <= 0 => l.ligWeekOver,
      _ when left.inDays > 0 => l.ligDaysLeft(left.inDays),
      _ when left.inHours > 0 => l.ligHoursLeft(left.inHours),
      _ => l.ligMinutesLeft(left.inMinutes < 1 ? 1 : left.inMinutes),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(AppIcons.clock, size: 16, color: widget.color, strokeWidth: 2.2),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: AppTypography.body(14, weight: FontWeight.w800, color: widget.color),
          ),
        ),
      ],
    );
  }
}

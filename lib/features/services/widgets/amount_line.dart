import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Özet satırı: ad solda, tutar sağda. Dar ekranda ve büyük yazıda ikisi yan yana sığmazsa tutar alt satıra iner.
class AmountLine extends StatelessWidget {
  const AmountLine({super.key, required this.label, required this.value, this.valueColor});

  final String label, value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(label, style: AppTypography.body(14, color: p.mut)),
          Text(value, style: AppTypography.number(14, color: valueColor ?? p.ink)),
        ],
      ),
    );
  }
}

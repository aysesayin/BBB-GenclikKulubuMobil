import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../apply/widgets/apply_parts.dart' show requiredFieldSemantics;

/// Zorunlu, listeden seçilen alan (il, ilçe): etiketi ve hatası [AppTextField] ile aynı düzende.
class InvoiceSelectField extends StatelessWidget {
  const InvoiceSelectField({
    super.key,
    required this.label,
    required this.hint,
    required this.options,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final String label, hint;
  final List<String> options;
  final String? value, errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final change = onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: Text('$label *', style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink))),
        const SizedBox(height: 6),
        Semantics(
          label: requiredFieldSemantics(context.l10n, label),
          child: DropdownButtonFormField<String>(
            // Alan kendi değerini tutar: dışarıdan değişince yeniden kurulur.
            key: ValueKey(value),
            initialValue: value,
            hint: Text(hint, style: AppTypography.body(15, color: p.mut)),
            isExpanded: true,
            menuMaxHeight: 360,
            borderRadius: BorderRadius.circular(AppRadii.md),
            dropdownColor: p.sf,
            icon: AppIcon(AppIcons.chevronDown, size: 18, color: p.mut, strokeWidth: 2.6),
            // Satır yüksekliği açık verilir: büyük yazıda seçili ad kırpılmaz.
            style: AppTypography.body(15, color: p.ink, height: 1.4),
            decoration: InputDecoration(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14), errorText: errorText),
            selectedItemBuilder: (_) => [for (final o in options) Text(o, maxLines: 1, overflow: TextOverflow.ellipsis)],
            items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
            onChanged: change == null
                ? null
                : (v) {
                    if (v != null) change(v);
                  },
          ),
        ),
      ],
    );
  }
}

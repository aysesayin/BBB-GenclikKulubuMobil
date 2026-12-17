import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'profile_menu.dart';

/// Kolay Mod menüsü: en fazla 5 büyük satır ([primary]); kalanlar ([secondary]) "Daha fazla"
/// çerçeveli butonuna dokununca hemen altında aynı boyutta ikinci bir kart olarak açılır. Düğme yerinde kalır
/// ("Daha az" olur, yeniden kapatır): odak kaybolmaz, açık / kapalı bilgisi düğmede (WCAG 2.4.3 / 4.1.2).
class EasyProfileMenu extends StatefulWidget {
  const EasyProfileMenu({super.key, required this.label, required this.primary, required this.secondary});

  final String label;
  final List<ProfileMenuItem> primary, secondary;

  @override
  State<EasyProfileMenu> createState() => _EasyProfileMenuState();
}

class _EasyProfileMenuState extends State<EasyProfileMenu> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final primary = widget.primary.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileMenu(label: widget.label, items: primary, large: true, margin: const EdgeInsets.fromLTRB(20, 20, 20, 16)),
        if (widget.secondary.isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, _expanded ? 16 : 28),
            child: _MoreToggle(
              label: _expanded ? l.a11yProfileShowLess : l.commonSeeMore,
              expanded: _expanded,
              onTap: () => setState(() => _expanded = !_expanded),
            ),
          ),
          if (_expanded)
            ProfileMenu(label: l.commonSeeMore, items: widget.secondary, large: true, margin: const EdgeInsets.fromLTRB(20, 0, 20, 28)),
        ],
      ],
    );
  }
}

/// [AppButton.outline] (büyük) görünümünde açılır bölüm düğmesi; AppButton `expanded` bilgisi taşımadığı için
/// Pressable ile çizilir.
class _MoreToggle extends StatelessWidget {
  const _MoreToggle({required this.label, required this.expanded, required this.onTap});

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.light,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      expanded: expanded,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: p.teal, width: 2)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RotatedBox(
                quarterTurns: expanded ? 2 : 0,
                child: AppIcon(AppIcons.chevronDown, size: 20, color: p.teal, strokeWidth: 2.4),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypography.buttonL.copyWith(color: p.teal),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

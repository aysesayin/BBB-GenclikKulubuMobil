import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/projects/project.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../l10n/l10n.dart';
import '../../services/pool/widgets/pool_service_row.dart';
import '../../services/widgets/registration_notice.dart';
import '../../services/widgets/svc_format.dart';

/// Proje programı kartı: tesis adı (tesis süzgeci seçiliyken dönem), dönem, yaş/gün/saat satırı; altta ücret ve kayıt rozeti ("Antrenör seçer",
/// "N yer"…). Basınca havuz programı gibi açılır: seansla satılan → seans ekranı, diğerleri program sayfası.
class ProjectProgramCard extends StatelessWidget {
  const ProjectProgramCard({super.key, required this.program, this.showFacility = true});

  final ProjectProgram program;

  /// false → tesis süzgeci seçili: kartlarda aynı tesis adı tekrar etmez, başlık dönem olur.
  final bool showFacility;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final item = program.item;
    final termName = program.termName.isNotEmpty ? program.termName : item.termLabel;
    final facility = program.facilityName.isNotEmpty ? program.facilityName : item.displayTitle;
    final title = showFacility || termName.isEmpty ? facility : termName;
    final term = title == termName ? '' : termName;
    final meta = PoolFmt.meta(context, item);
    final reg = item.registration;
    final left = item.remaining;
    final full = reg?.occupancy == Occupancy.full;
    final spots = item.registrationOpen && !full && left != null && left > 0 ? l.havuzRemaining(Fmt.number(left)) : null;
    final badge = spots == null ? registrationBadge(context, reg) : null;
    final price = SvcFmt.price(context, item.price);
    final unit = item.isFree ? '' : SvcFmt.unit(context, item.priceUnit);
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: AppRadii.tile,
      semanticLabel: [title, term, meta, [price, unit].where((s) => s.isNotEmpty).join(' '), ?spots, ?badge]
          .where((s) => s.isNotEmpty)
          .join(', '),
      onTap: () => openPoolItem(context, item),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UnbrokenText(title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                if (term.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(term, style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut, height: 1.35)),
                ],
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(meta, style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut, height: 1.35)),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Badge(
                      label: [price, unit].where((s) => s.isNotEmpty).join(' '),
                      color: item.isFree ? p.successSoft : p.sf2,
                      textColor: item.isFree ? p.successText : p.ink,
                    ),
                    if (spots != null) _Badge(label: spots, color: p.successSoft, textColor: p.successText),
                    if (badge != null) _Badge(label: badge, color: p.sf2, textColor: p.ink),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppIcon(AppIcons.chevronRight, size: 20, color: p.mut),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, required this.textColor});

  final String label;
  final Color color, textColor;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 22),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
    child: Text(label, style: AppTypography.body(11, weight: FontWeight.w900, color: textColor, height: 1.5)),
  );
}

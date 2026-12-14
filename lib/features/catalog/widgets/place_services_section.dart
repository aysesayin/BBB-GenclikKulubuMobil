import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/place_repository.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../../places/widgets/place_sections.dart';
import '../view_model/place_services_view_model.dart';

/// Yer / tesis detayı "Hizmetler" (`tesisler/{id}/hizmetler`): hizmet adı, branş ve açıklama; programı olan hizmete
/// dokununca program(lar) açılır. Liste boşsa ya da alınamazsa [fallback] (detaydaki olanaklar) çizilir.
class PlaceServicesSection extends StatelessWidget {
  const PlaceServicesSection({super.key, required this.placeId, this.fallback});

  final String placeId;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => PlaceServicesViewModel(sl<PlaceRepository>(), placeId)..load(),
        child: _Body(fallback: fallback),
      );
}

class _Body extends StatelessWidget {
  const _Body({this.fallback});

  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlaceServicesViewModel>();
    final items = vm.items;
    if (items.isEmpty) return vm.state.isLoading ? const SizedBox.shrink() : (fallback ?? const SizedBox.shrink());
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: PlaceSection(
        title: context.l10n.ktlServicesTitle,
        gap: 10,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ServiceRow(item: items[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.item});

  final PlaceOffering item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final link = item.link;
    final subtitle = [?item.branchName, ?item.description].where((s) => s != item.name).join(' · ');
    return Semantics(
      button: link != null,
      label: link == null ? null : context.l10n.ktlServiceOpen(item.name),
      child: Material(
        color: p.sf2,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: link == null ? null : () => openLink(context, link),
          borderRadius: BorderRadius.circular(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: context.touchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(subtitle, style: AppTypography.body(13, weight: FontWeight.w600, height: 1.4, color: p.mut)),
                        ],
                      ],
                    ),
                  ),
                  if (link != null) ...[
                    const SizedBox(width: 8),
                    ExcludeSemantics(child: AppIcon(AppIcons.chevronRight, size: 18, color: p.ink, strokeWidth: 2.4)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

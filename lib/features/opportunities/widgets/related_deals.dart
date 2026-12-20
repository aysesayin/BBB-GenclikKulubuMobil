import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/opportunities/opportunity.dart';
import '../view_model/opportunity_detail_view_model.dart';
import 'deal_card.dart';
import 'favorite_guard.dart';

/// Detayın altındaki "İş ortağının diğer fırsatları" / "Benzer fırsatlar" bölümü: liste kartıyla ([DealCard]) aynı
/// kartlar, alt alta (büyük yazıda ve Kolay Mod'da da taşmaz). Boş listede çağıran bölümü hiç çizmez.
class RelatedDeals extends StatelessWidget {
  const RelatedDeals({super.key, required this.title, required this.deals});

  final String title;
  final List<Opportunity> deals;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OpportunityDetailViewModel>();
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: title, padding: const EdgeInsets.only(top: 24, bottom: 12)),
        for (final (i, d) in deals.indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          DealCard(
            key: ValueKey('related-${d.id}'),
            deal: d.copyWith(isFavorite: vm.isRelatedFavorite(d)),
            now: now,
            onTap: () => context.push(Routes.opportunity(d.id)),
            onFavorite: () => guardFavorite(context, () async {
              final messenger = ScaffoldMessenger.of(context);
              final AppException? error = await vm.toggleRelatedFavorite(d);
              if (error != null && context.mounted) {
                messenger.showSnackBar(SnackBar(content: Text(errorMessageOf(context, error))));
              }
            }),
          ),
        ],
      ],
    );
  }
}

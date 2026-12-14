import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/profile/support.dart';
import '../../../l10n/l10n.dart';
import '../../content/optional_content.dart';
import '../../profile/support/widgets/support_lists.dart';
import '../view_model/faq_view_model.dart';

/// Ekranın konusuna ait SSS bölümü (backend `docs/entegrasyon/mobil-sss.md` §2): başlık + akordeon, en çok
/// [maxItems] soru ve "Tümünü gör" (SSS sayfası). Yüklenirken, boşken ve hatada hiç çizilmez (ekran bozulmaz).
class FaqSection extends StatelessWidget {
  const FaqSection({super.key, required this.category, this.maxItems = 5, this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 0)});

  final FaqCategory category;
  final int maxItems;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final repo = optionalContentRepository();
    if (repo == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      create: (_) => FaqViewModel(repo, category: category)..load(),
      child: _Body(maxItems: maxItems, padding: padding),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.maxItems, required this.padding});

  final int maxItems;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FaqViewModel>();
    final items = switch (vm.state) {
      ViewSuccess<List<FaqItem>>(:final data) => data,
      ViewLoading<List<FaqItem>>(:final previous?) => previous,
      _ => const <FaqItem>[],
    };
    if (items.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final shown = items.take(maxItems).toList();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: l.icrFaqTitle,
            padding: EdgeInsets.zero,
            actionLabel: items.length > shown.length ? l.commonSeeAll : null,
            onAction: items.length > shown.length ? () => context.push(Routes.faq) : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          FaqList(items: shown, openIndex: vm.openIndex, onToggle: vm.toggle),
        ],
      ),
    );
  }
}

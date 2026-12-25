import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/content/slider_paths.dart';
import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/profile/support.dart';
import '../../../data/repositories/content_repository.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../profile/support/widgets/support_lists.dart';
import '../../profile/widgets/list_skeleton.dart';
import '../view_model/faq_view_model.dart';

/// Sıkça sorulan sorular (tam ekran; site `/sss`): yayındaki bütün sorular panel kategorilerinin başlıkları altında
/// (kategori listesi yoksa düz liste), [focusId] (`/sss#soru-{id}`) açık.
class FaqView extends StatelessWidget {
  const FaqView({super.key, this.focusId});

  final String? focusId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => FaqViewModel(sl<ContentRepository>(), focusId: focusId)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FaqViewModel>();
    final l = context.l10n;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.icrFaqTitle),
          Expanded(
            child: ViewStateBuilder<List<FaqItem>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [420]),
              empty: (_) => EmptyState(title: l.icrFaqTitle, message: l.icrFaqEmpty),
              builder: (context, items, {required offline}) => ListView(
                padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.paddingOf(context).bottom + 32),
                children: [
                  const PageTopSlider(SliderPaths.faq, margin: EdgeInsets.only(bottom: 8)),
                  if (offline) const OfflineBanner(),
                  for (final (n, g) in vm.groupsOf(items).indexed) ...[
                    if (g.title case final title?)
                      Padding(
                        padding: EdgeInsets.only(top: n == 0 ? 8 : 24, bottom: AppSpacing.sm),
                        child: SectionHeader(title: title, padding: EdgeInsets.zero),
                      )
                    else if (n > 0)
                      const SizedBox(height: 24),
                    FaqList(
                      items: [for (final i in g.indexes) items[i]],
                      openIndex: g.indexes.indexOf(vm.openIndex),
                      onToggle: (i) => vm.toggle(g.indexes[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

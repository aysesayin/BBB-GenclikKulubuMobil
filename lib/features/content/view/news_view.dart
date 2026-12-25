import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/content/slider_paths.dart';
import '../../../core/di/locator.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/repositories/content_repository.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../profile/widgets/list_skeleton.dart';
import '../view_model/news_view_model.dart';
import '../widgets/news_row.dart';

/// Haberler / duyurular (site `/haberler`, `/duyurular`): tür çipleri, kategori süzgeci, sayfalı liste.
class NewsView extends StatelessWidget {
  const NewsView({super.key, this.kind = NewsKind.news});

  final NewsKind kind;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => NewsViewModel(sl<ContentRepository>(), kind: kind)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<NewsViewModel>();
    final l = context.l10n;
    final news = vm.kind == NewsKind.news;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: news ? l.icrNewsTitle : l.icrAnnouncementsTitle),
          PillRow(
            children: [
              FilterPill(label: l.icrNewsTitle, selected: news, onTap: () => vm.selectKind(NewsKind.news)),
              FilterPill(label: l.icrAnnouncementsTitle, selected: !news, onTap: () => vm.selectKind(NewsKind.announcement)),
            ],
          ),
          if (vm.categories.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: PillRow(
                children: [
                  FilterPill(label: l.commonAll, selected: vm.category == null, onTap: () => vm.selectCategory(null)),
                  for (final c in vm.categories)
                    FilterPill(label: c.name, selected: vm.category == c.slug, onTap: () => vm.selectCategory(c.slug)),
                ],
              ),
            ),
          Expanded(
            child: ViewStateBuilder<List<NewsItem>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [84, 84, 84, 84]),
              empty: (_) => EmptyState(
                title: news ? l.icrNewsTitle : l.icrAnnouncementsTitle,
                message: news ? l.icrNewsEmpty : l.icrAnnouncementsEmpty,
              ),
              builder: (context, items, {required offline}) => NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.metrics.extentAfter < 400) vm.loadMore();
                  return false;
                },
                child: RefreshIndicator(
                  onRefresh: vm.load,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 32),
                    itemCount: 1 + items.length + (offline ? 1 : 0) + (vm.loadingMore ? 1 : 0),
                    separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 0 : 10),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return PageTopSlider(
                          news ? SliderPaths.news : SliderPaths.announcements,
                          margin: const EdgeInsets.only(bottom: 16),
                        );
                      }
                      if (offline && i == 1) return const OfflineBanner();
                      final index = i - 1 - (offline ? 1 : 0);
                      if (index >= items.length) return const Center(child: CircularProgressIndicator.adaptive());
                      return NewsRow(item: items[index], kind: vm.kind);
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

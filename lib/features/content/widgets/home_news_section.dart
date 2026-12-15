import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../l10n/l10n.dart';
import '../optional_content.dart';
import '../view_model/home_site_content_view_model.dart';
import 'news_row.dart';

/// Ana sayfada son haberler + "Tümünü gör" (haber/duyuru listesi). Yüklenirken, boşken ve hatada çizilmez.
class HomeNewsSection extends StatefulWidget {
  const HomeNewsSection({super.key});

  @override
  State<HomeNewsSection> createState() => _HomeNewsSectionState();
}

/// Ana sayfa listesi tembel: ekrandan çıkan bölüm atılır, geri kaydırınca yeniden kurulurdu (uç yeniden istenir,
/// bölüm yanıt gelene dek boş kalıp içerik zıplar). Bölüm ve ViewModel'i liste yaşadıkça canlı tutulur.
class _HomeNewsSectionState extends State<HomeNewsSection> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final repo = optionalContentRepository();
    if (repo == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(create: (_) => HomeNewsViewModel(repo)..load(), child: const _Body());
  }
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<HomeNewsViewModel>().state;
    final items = switch (state) {
      ViewSuccess<List<NewsItem>>(:final data) => data,
      ViewError<List<NewsItem>>(:final cached?) => cached,
      _ => const <NewsItem>[],
    };
    if (items.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.icrHomeNewsTitle, actionLabel: l.commonSeeAll, onAction: () => context.push(Routes.news)),
          const SizedBox(height: AppSpacing.sm),
          for (final n in items)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: NewsRow(item: n),
            ),
        ],
      ),
    );
  }
}

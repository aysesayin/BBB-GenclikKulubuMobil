import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/repositories/content_repository.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../profile/widgets/list_skeleton.dart';
import '../view_model/content_page_view_model.dart';
import '../widgets/safe_html_text.dart';

/// Haber, duyuru ya da kurumsal sayfa (site `/haberler/{slug}`, `/duyurular/{slug}`, `/sayfa/{slug}`): kapak,
/// başlık, özet, temizlenmiş gövde ve görseller. Kurumun girmediği görsel gösterilmez (ortak karar 0048).
class ContentPageView extends StatelessWidget {
  const ContentPageView({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ContentPageViewModel(sl<ContentRepository>(), slug)..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ContentPageViewModel>();
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: vm.state.dataOrNull?.title ?? '', titleSize: 20),
          Expanded(
            child: ViewStateBuilder<ContentPage>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [200, 60, 240]),
              builder: (context, page, {required offline}) => _Content(page: page, offline: offline),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.page, required this.offline});

  final ContentPage page;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.paddingOf(context).bottom + 32),
      children: [
        if (page.sitePath case final path?) PageTopSlider(path, margin: const EdgeInsets.only(bottom: 16)),
        if (offline) const OfflineBanner(),
        if (page.coverUrl case final url?) ...[
          _Image(url: url, alt: page.coverAlt),
          const SizedBox(height: AppSpacing.md),
        ],
        Semantics(header: true, child: Text(page.title, style: AppTypography.display(24, color: p.ink))),
        if (page.summary case final s?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(s, style: AppTypography.body(15, weight: FontWeight.w700, color: p.mut, height: 1.45)),
        ],
        if (page.html.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          SafeHtmlText(page.html, fontSize: 15, color: p.ink),
        ],
        if (page.gallery.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Semantics(header: true, child: Text(l.icrContentGallery, style: AppTypography.display(19, color: p.ink))),
          for (final url in page.gallery) ...[const SizedBox(height: AppSpacing.sm), _Image(url: url)],
        ],
      ],
    );
  }
}

class _Image extends StatelessWidget {
  const _Image({required this.url, this.alt});

  final String url;
  final String? alt;

  @override
  Widget build(BuildContext context) {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        memCacheWidth: imageCacheWidth(context),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      ),
    );
    // Alt metni olmayan görsel (galeri dahil; sunucu alanı yok) adsız "görsel" diye okunmaz (WCAG 1.1.1).
    final a = alt;
    if (a == null || a.isEmpty) return ExcludeSemantics(child: image);
    return Semantics(image: true, label: a, excludeSemantics: true, child: image);
  }
}

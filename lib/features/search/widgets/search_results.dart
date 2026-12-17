import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/a11y.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/app_link.dart';
import '../../../data/models/search/search_response.dart';
import '../../../data/models/search/search_result.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../../home/widgets/home_icons.dart';
import '../view_model/search_view_model.dart';
import 'search_empty.dart';

/// Sorgu varken: sekme çipleri (grup toplamlarıyla) + gruplu sonuçlar (150 ms fade). Yanıt gelip yazma durunca sonuç
/// sayısı ("12 sonuç bulundu" / "Sonuç bulunamadı") ya da hata ekran okuyucuya bir kez söylenir (WCAG 4.1.3).
class SearchResultsPane extends StatefulWidget {
  const SearchResultsPane({super.key, required this.onPick});

  /// Öneri / etiket dokunuşu: alanı doldurur ve arar.
  final ValueChanged<String> onPick;

  @override
  State<SearchResultsPane> createState() => _SearchResultsPaneState();
}

class _SearchResultsPaneState extends State<SearchResultsPane> {
  /// Yazarken gelen her ara yanıt okunmasın: sonuç bu kadar değişmeden kalınca söylenir.
  static const _settle = Duration(milliseconds: 900);

  Timer? _announceTimer;

  /// Söylenmeyi bekleyen ve en son söylenen yanıt (aynı yanıt — sekme değişimi — ikinci kez söylenmez).
  Object? _pending, _announced;

  void _scheduleAnnounce(ViewState<SearchResponse> state) {
    final Object? key = switch (state) {
      ViewSuccess(:final data) => data,
      ViewError(:final error) => error,
      _ => null,
    };
    if (key == null) {
      _announceTimer?.cancel();
      _pending = null;
      return;
    }
    if (identical(key, _pending) || identical(key, _announced)) return;
    _pending = key;
    _announceTimer?.cancel();
    _announceTimer = Timer(_settle, () {
      if (!mounted) return;
      _announced = key;
      final l = context.l10n;
      context.announce(state is ViewSuccess<SearchResponse> ? l.a11yServicesSearchCount(state.data.total) : l.a11yServicesSearchFailed);
    });
  }

  @override
  void dispose() {
    _announceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SearchViewModel>();
    final state = vm.results;
    _scheduleAnnounce(state);
    final Widget body = switch (state) {
      ViewError(:final error) => ErrorStateView(error: error, onRetry: () => vm.submit(vm.query)),
      ViewSuccess(:final data) when data.groups.isEmpty => SearchEmptyResults(
        query: vm.query.trim(),
        suggestion: vm.suggestion,
        popular: vm.popular,
        onPick: widget.onPick,
      ),
      ViewSuccess() || ViewLoading(previous: _?) => _ResultList(vm: vm),
      _ => const _ResultsSkeleton(),
    };
    final key = switch (body) {
      _ResultList() => 'list-${vm.category}-${identityHashCode(state.dataOrNull)}',
      _ResultsSkeleton() => 'skeleton',
      _ => 'other-${vm.query}',
    };
    return AnimatedSwitcher(
      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
      child: KeyedSubtree(key: ValueKey(key), child: body),
    );
  }
}

/// Grup kodunun başlığı (sekme ve grup başlığı).
String searchCategoryLabel(AppLocalizations l, String category) => switch (category) {
  SearchCategories.facility => l.icrSearchCatFacility,
  SearchCategories.pool => l.icrSearchCatPool,
  SearchCategories.sportsSchool => l.icrSearchCatSportsSchool,
  SearchCategories.tennis => l.icrSearchCatTennis,
  SearchCategories.event => l.icrSearchCatEvent,
  SearchCategories.news => l.icrSearchCatNews,
  SearchCategories.announcement => l.icrSearchCatAnnouncement,
  SearchCategories.faq => l.icrSearchCatFaq,
  SearchCategories.opportunity => l.icrSearchCatOpportunity,
  _ => l.icrSearchCatPage,
};

class _ResultList extends StatelessWidget {
  const _ResultList({required this.vm});

  final SearchViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    // Gruplar tek tek öğelere açılır (başlık | satır | "Tümünü gör"): sekmede loadMore tek grubu yüzlerce satıra büyütür;
    // tek Column ekran dışındakiler ve resimleri dahil hepsini bir anda kurup çizerdi, builder yalnız görüneni kurar.
    final entries = <_Entry>[
      for (final g in vm.groups) ...[
        _HeaderEntry(g.category),
        for (final item in g.items) _ItemEntry(item),
        // Özette grubun tamamı gösterilmiyorsa sekmeye geçiş.
        if (vm.category == null && g.total > g.items.length) _SeeAllEntry(g.category),
      ],
    ];
    final loading = vm.pageLoading;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300) vm.loadMore();
        return false;
      },
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(0, 8, 0, 24 + MediaQuery.paddingOf(context).bottom),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: 1 + entries.length + (loading ? 1 : 0),
        itemBuilder: (_, i) {
          if (i == 0) {
            return PillRow(
              children: [
                FilterPill(
                  label: l.searchTabCount(l.commonAll, vm.countFor(null)),
                  selected: vm.category == null,
                  onTap: () => vm.selectCategory(null),
                ),
                for (final c in vm.categories)
                  FilterPill(
                    label: l.searchTabCount(searchCategoryLabel(l, c), vm.countFor(c)),
                    selected: vm.category == c,
                    onTap: () => vm.selectCategory(c),
                  ),
              ],
            );
          }
          if (i > entries.length) {
            return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator.adaptive()));
          }
          // Boşluklar eski Column ile aynı: grup üstü 22, satırlar arası 8, yatay 20.
          return switch (entries[i - 1]) {
            _HeaderEntry(:final category) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: Semantics(
                header: true,
                child: Text(
                  context.upper(searchCategoryLabel(l, category)),
                  style: AppTypography.body(13, weight: FontWeight.w900, color: p.mut).copyWith(letterSpacing: .6),
                ),
              ),
            ),
            _ItemEntry(:final item) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: _ResultRow(item: item, vm: vm),
            ),
            _SeeAllEntry(:final category) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton.text(
                  label: l.commonSeeAll,
                  size: AppButtonSize.small,
                  expand: false,
                  onPressed: () => vm.selectCategory(category),
                ),
              ),
            ),
          };
        },
      ),
    );
  }
}

/// Düz sonuç listesinin bir öğesi (tembel kurulum için gruplar açılır).
sealed class _Entry {
  const _Entry();
}

final class _HeaderEntry extends _Entry {
  const _HeaderEntry(this.category);
  final String category;
}

final class _ItemEntry extends _Entry {
  const _ItemEntry(this.item);
  final SearchResult item;
}

final class _SeeAllEntry extends _Entry {
  const _SeeAllEntry(this.category);
  final String category;
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.item, required this.vm});

  final SearchResult item;
  final SearchViewModel vm;

  (String, Color) _look(AppPalette p) => switch (SearchCategories.of(item)) {
    SearchCategories.opportunity => (HomeIcons.tagPlain, p.tile1),
    SearchCategories.event => (AppIcons.calendar, p.tile2),
    SearchCategories.facility => (AppIcons.pin, p.tile3),
    SearchCategories.pool => (AppIcons.pool, p.tile4),
    SearchCategories.sportsSchool => (AppIcons.ball, p.tile5),
    SearchCategories.tennis => (AppIcons.tennis, p.tile5),
    SearchCategories.news => (AppIcons.book, p.tile6),
    SearchCategories.announcement => (AppIcons.megaphone, p.tile6),
    SearchCategories.faq => (AppIcons.question, p.tile4),
    _ => (AppIcons.info, p.tile3),
  };

  void _open(BuildContext context) {
    vm.onResultTap(item);
    Haptics.selection();
    final link = item.link;
    // Kurs / havuz / tenis: sitedeki gibi program sayfası (adres adıyla açılır, beklemeden); seansla satılan programda
    // (kort kiralama) Başvur seans ekranına geçer. Doğrudan seans ekranı açılmaz: seans ucu adı tanımaz (havuz sonucu
    // hata verirdi), dönemlik programın (kurs, spor okulu) takviminde de seans yoktur.
    if (link case AppLink(type: 'sessions' || 'event', :final id?) when item.type == SearchResultType.program) {
      context.push(Routes.event(id));
      return;
    }
    if (link != null) return openLink(context, link);
    // Mock sözleşmesi: bağlantısız sonuç türüne göre açılır.
    final route = switch (item.type) {
      SearchResultType.opportunity => Routes.opportunity(item.id),
      SearchResultType.reward => Routes.reward(item.id),
      SearchResultType.event => Routes.event(item.id),
      SearchResultType.place => Routes.place(item.id),
      SearchResultType.program => Routes.sessions(item.id),
      _ => null,
    };
    if (route != null) context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, tone) = _look(p);
    final tile = IconTile(icon: icon, color: tone, size: 48, radius: 14, iconSize: 22);
    return Pressable(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(18),
      semanticLabel: item.subtitle.isEmpty ? item.title : '${item.title}, ${item.subtitle}',
      child: ExcludeSemantics(
        child: Material(
          color: p.sf,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                if (item.imageUrl case final url?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    // 48 px'lik küçük resim tam çözünürlükte çözülmesin; yalnız genişlik verilir, oran korunur
                    // (cover: yatay kaynaklar için 2 kat pay).
                    child: CachedNetworkImage(
                      imageUrl: url,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      memCacheWidth: (2 * 48 * MediaQuery.devicePixelRatioOf(context)).round(),
                      errorWidget: (_, _, _) => tile,
                    ),
                  )
                else
                  tile,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                      ),
                      if (item.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(12, color: p.mut)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultsSkeleton extends StatelessWidget {
  const _ResultsSkeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      children: [
        const Row(
          children: [SkeletonBox(width: 92, height: 40, radius: 20), SizedBox(width: 8), SkeletonBox(width: 110, height: 40, radius: 20)],
        ),
        const SizedBox(height: 22),
        const SkeletonBox(width: 90, height: 13, radius: 6),
        for (var i = 0; i < 4; i++) ...[const SizedBox(height: 8), const SkeletonBox(height: 68, radius: 18)],
      ],
    ),
  );
}

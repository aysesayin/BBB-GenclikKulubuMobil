import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/content/slider_paths.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/events/event_item.dart';
import '../../../data/models/map/map_pin.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../view_model/event_list_view_model.dart';
import '../widgets/day_strip.dart';
import '../widgets/event_card.dart';

/// G1 · Etkinlik listesi (Keşfet sekmesi içinde, alt navigasyon görünür).
class EventListView extends StatelessWidget {
  const EventListView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => EventListViewModel(sl<EventRepository>())..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<EventListViewModel>();
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(
            title: l.eventListTitle,
            titleSize: 28,
            onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
            // Harita etkinlik katmanında açılır (canlıda etkinlik, tesisinin konumunda gösterilir).
            trailing: [
              AppIconButton(
                icon: AppIcons.calendar,
                semanticLabel: l.ktlCalendarOpen,
                background: p.sf,
                onPressed: () => context.push(Routes.calendar),
              ),
              AppIconButton(
                icon: AppIcons.map,
                semanticLabel: l.eventShowOnMap,
                background: p.sf,
                onPressed: () => context.push(Uri(path: Routes.map, queryParameters: {'layer': MapLayer.events.apiValue}).toString()),
              ),
            ],
          ),
          DayStrip(days: vm.days, isSelected: vm.isSelectedDay, hasEvents: vm.hasEventsOn, onPick: vm.selectDay),
          Expanded(
            child: RefreshIndicator(
              onRefresh: vm.refresh,
              color: p.teal,
              child: ViewStateBuilder<EventFeed>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const _ListSkeleton(),
                empty: (_) => EmptyState(title: l.eventEmptyTitle, message: l.eventEmptyMessage),
                builder: (context, _, {required offline}) => _Content(offline: offline),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<EventListViewModel>();
    final events = vm.events;
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    // Kartlar tembel kurulur: yüzlerce etkinlik tek seferde çizilmesin (sliver liste).
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PageTopSlider(SliderPaths.events),
              if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 6, 20, 0)),
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: PillRow(
                  children: [
                    FilterPill(label: l.commonAll, selected: vm.categoryId == null, onTap: () => vm.selectCategory(null)),
                    for (final c in vm.categories)
                      FilterPill(label: c.label, selected: vm.categoryId == c.id, onTap: () => vm.selectCategory(c.id)),
                  ],
                ),
              ),
              // Ücret süzgeci (site gibi: Ücretsiz + ücretli / Ücretsiz / Ücretli); kategori çiplerinden küçük.
              Semantics(
                container: true,
                label: l.eventFeeLabel,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: PillRow(
                    children: [
                      for (final (fee, label) in [
                        (EventFee.all, l.eventFeeAll),
                        (EventFee.free, l.eventFree),
                        (EventFee.paid, l.eventFeePaid),
                      ])
                        FilterPill(
                          label: label,
                          selected: vm.fee == fee,
                          onTap: () => vm.selectFee(fee),
                          height: 36,
                          horizontalPadding: 12,
                          fontSize: 13,
                        ),
                    ],
                  ),
                ),
              ),
              // Kategori, ücret ya da gün değişince sonuç sayısı ekran okuyucuya söylenir (WCAG 4.1.3).
              if (events.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      l.a11yEventsCount(events.length),
                      style: AppTypography.body(13, weight: FontWeight.w800, color: context.palette.mut),
                    ),
                  ),
                ),
              if (events.isEmpty)
                EmptyState(
                  title: l.eventEmptyTitle,
                  message: l.eventEmptyMessage,
                  ctaLabel: vm.hasFilters ? l.eventEmptyCta : null,
                  onCta: vm.hasFilters ? vm.clearFilters : null,
                ),
            ],
          ),
        ),
        if (events.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index.isOdd) return const SizedBox(height: 14);
                  final event = events[index ~/ 2];
                  return EventCard(event: event, onTap: () => context.push(Routes.event(event.id)));
                },
                childCount: events.length * 2 - 1,
              ),
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: bottom)),
      ],
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          children: [
            Row(children: [for (final w in [64.0, 72.0, 90.0]) ...[SkeletonBox(width: w, height: 40, radius: 20), const SizedBox(width: 8)]]),
            for (var i = 0; i < 3; i++) ...[
              const SizedBox(height: 14),
              const SkeletonBox(height: 110, radius: AppRadii.card),
              const SizedBox(height: 10),
              const SkeletonBox(width: 220, height: 18),
              const SizedBox(height: 8),
              const SkeletonBox(width: 160, height: 14),
              const SizedBox(height: 8),
              const SkeletonBox(height: 8, radius: 4),
            ],
          ],
        ),
      );
}

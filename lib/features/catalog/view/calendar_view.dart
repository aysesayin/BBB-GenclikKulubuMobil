import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/catalog_repository.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/day_strip.dart';
import '../../events/widgets/event_format.dart';
import '../view_model/calendar_view_model.dart';
import '../widgets/calendar_session_card.dart';

/// Genel takvim (`GET takvim`, sitedeki "Takvim"): gün şeridi + o günün seansları. Etkinlik detaya, diğer
/// programlar seans ekranına açılır.
class CalendarView extends StatelessWidget {
  const CalendarView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => CalendarViewModel(sl<CatalogRepository>())..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<CalendarViewModel>();
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(
            title: l.ktlCalendarTitle,
            titleSize: 28,
            onBack: () => context.canPop() ? context.pop() : context.go(Routes.events),
          ),
          DayStrip(days: vm.days, isSelected: vm.isSelected, hasEvents: vm.hasSessions, onPick: vm.selectDay),
          Expanded(
            child: RefreshIndicator(
              onRefresh: vm.refresh,
              color: p.teal,
              child: ViewStateBuilder<List<CalendarDay>>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const _Skeleton(),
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
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<CalendarViewModel>();
    final day = vm.selectedDay;
    final sessions = vm.sessions;
    final special = day?.specialDayNote ?? day?.specialDayType;
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 10)),
        Semantics(
          header: true,
          child: Text(EventFormat.fullDay(context, vm.selected), style: AppTypography.display(20, color: p.ink)),
        ),
        if (special != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(16)),
            child: Text(
              '${l.ktlCalendarSpecialDay} · $special',
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (sessions.isEmpty)
          EmptyState(title: l.ktlCalendarEmptyTitle, message: l.ktlCalendarEmptyMessage)
        else
          for (var i = 0; i < sessions.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            CalendarSessionCard(
              session: sessions[i],
              onTap: () => context.push(
                sessions[i].isEvent ? Routes.event(sessions[i].programId) : Routes.sessions(sessions[i].programId),
              ),
            ),
          ],
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          children: [
            const SkeletonBox(width: 180, height: 22),
            for (var i = 0; i < 4; i++) ...[const SizedBox(height: 12), const SkeletonBox(height: 84, radius: 20)],
          ],
        ),
      );
}

import 'dart:async';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/profile/my_rating.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../l10n/l10n.dart';
import '../../catalog/widgets/program_lessons_section.dart';
import '../../faq/widgets/faq_section.dart';
import '../../ratings/widgets/ratings_section.dart';
import '../../services/apply/view_model/application_form_view_model.dart';
import '../../services/series/widgets/program_periods_section.dart';
import '../../services/widgets/svc_navigation.dart';
import '../view_model/event_detail_view_model.dart';
import '../widgets/event_apply_bar.dart';
import '../widgets/event_cover.dart';
import '../widgets/event_format.dart';
import '../widgets/event_info_sections.dart';
import '../widgets/event_registration_box.dart';
import '../widgets/events_icons.dart';

/// G2 · Etkinlik detayı (tam ekran). iOS 393 ve Android 360 düzenleri aynı esnek yerleşimle çalışır.
class EventDetailView extends StatelessWidget {
  const EventDetailView({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => EventDetailViewModel(sl<EventRepository>(), id)..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  /// Başvuru bilgileri ekranını açar (form, onay, beyan, bekleme onayı); başarıda sonuçla döner. Seans seçilerek
  /// satılan programda (kort kiralama) önce tarih ve saat gerekir: seans ekranı açılır, başvuru oradan sürer.
  Future<void> _apply(BuildContext context, EventDetailViewModel vm) async {
    if (!vm.canApply) return;
    if (vm.opensSessions) {
      openSessions(context, vm.programId);
      return;
    }
    final l = context.l10n;
    final args = ApplicationFormArgs(programId: vm.programId, source: ApplySource.event, waitlistMode: vm.waitlistMode);
    vm.setApplying(value: true);
    final result = await context.push<EventApplyResult>(Routes.apply(vm.programId), extra: args);
    if (vm.isDisposed) return;
    vm.setApplying(value: false);
    if (result == null || !context.mounted) return;
    final outcome = vm.applied(result);
    if (outcome == null) return;
    final text = switch (outcome.kind) {
      EventApplyKind.paymentPending => [l.eventPaymentPending, ?outcome.message].join(' '),
      EventApplyKind.paymentProcessing => l.svcPayPending,
      EventApplyKind.failed => outcome.message ?? l.svcPayDeclined,
      EventApplyKind.waitlisted => outcome.message ?? l.eventWaitlisted,
      _ => outcome.message ?? l.eventApplied,
    };
    final toApplications = outcome.kind == EventApplyKind.paymentPending || outcome.kind == EventApplyKind.paymentProcessing;
    // Başvurularım Profil sekmesinin içinde: tam ekran detaydan `push` sekme kabuğunu kök yığına ikinci kez koyar
    // (aynı sayfa anahtarı, Navigator assert'i); `go` sekmeye geçer.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: toApplications ? SnackBarAction(label: l.svcAppsTitle, onPressed: () => context.go(Routes.applications)) : null,
        ),
      );
  }

  void _share(BuildContext context, EventDetail e) {
    final text = context.l10n.eventShareText(e.title, ApiEndpoints.eventShareLink(e.id));
    SharePlus.instance.share(ShareParams(text: text));
  }

  /// Cihaz takvimine ekler: Android'de takvim uygulamasının "yeni etkinlik" ekranı (izin gerekmez), iOS'ta sistem
  /// penceresi (iOS 17+ izinsiz; 15–16'da takvim izni sorulur). Bitiş bilinmiyorsa 2 saat varsayılır.
  /// Sonuç beklenmez: eklenti iOS 17+'da sonucu hiç döndürmüyor; yalnız açıkça başarısızsa uyarı çıkar.
  void _addToCalendar(BuildContext context, EventDetail e) {
    final message = context.l10n.eventCalendarFailed;
    final messenger = ScaffoldMessenger.of(context);
    void failed() => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    final event = Event(
      title: e.title,
      location: e.placeName.isEmpty ? null : e.placeName,
      startDate: e.startsAt,
      endDate: e.endsAt != null && e.endsAt!.isAfter(e.startsAt) ? e.endsAt! : e.startsAt.add(const Duration(hours: 2)),
    );
    unawaited(
      Add2Calendar.addEvent2Cal(event).then(
        (ok) {
          if (!ok) failed();
        },
        onError: (Object _) => failed(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<EventDetailViewModel>();
    final data = vm.state.dataOrNull;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: p.sf,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ViewStateBuilder<EventDetail>(
                    state: vm.state,
                    onRetry: vm.load,
                    skeleton: (_) => const _DetailSkeleton(),
                    builder: (context, e, {required offline}) => _Content(event: e, offline: offline),
                  ),
                ),
                Positioned(
                  top: top + 8,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      CoverIconButton(icon: AppIcons.back, semanticLabel: l.commonBack, onPressed: () => context.canPop() ? context.pop() : context.go(Routes.events)),
                      const Spacer(),
                      if (data != null)
                        CoverIconButton(icon: EventIcons.share, iconSize: 20, semanticLabel: l.commonShare, onPressed: () => _share(context, data)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (data != null)
            EventApplyBar(
              cta: vm.cta,
              busy: vm.applying,
              onApply: () => AuthGate.guard(context, () => _apply(context, vm), title: l.eventGuestTitle),
              onCalendar: () => _addToCalendar(context, data),
            ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.event, required this.offline});

  final EventDetail event;
  final bool offline;

  String _age(BuildContext context) {
    final l = context.l10n;
    return switch ((event.ageMin, event.ageMax)) {
      (final int min, final int max) => l.eventAgeRange(min, max),
      (final int min, null) => l.eventAgeMin(min),
      _ => l.eventAgeAll,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final e = event;
    final deadline = e.applyDeadline;
    final placeId = e.placeId;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EventCover(cover: e.cover, icon: e.icon, tone: e.tone, url: e.coverUrl),
          Transform.translate(
            offset: const Offset(0, -28),
            child: Container(
              decoration: BoxDecoration(color: p.sf, borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadii.xl))),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offline) const Padding(padding: EdgeInsets.only(bottom: 16), child: OfflineBanner(margin: EdgeInsets.zero)),
                  EventChips(event: e),
                  const SizedBox(height: 16),
                  Semantics(header: true, child: Text(e.title, style: AppTypography.display(28, height: 1.08, color: p.ink))),
                  const SizedBox(height: 16),
                  EventInfoRow(
                    icon: AppIcons.calendar,
                    title: EventFormat.detailWhen(context, e.startsAt, e.endsAt),
                    subtitle: deadline == null ? null : l.eventApplyDeadline(EventFormat.dayMonth(context, deadline)),
                  ),
                  const SizedBox(height: 12),
                  EventInfoRow(
                    icon: AppIcons.pin,
                    title: e.placeName,
                    subtitle: e.placeNote,
                    semanticLabel: l.eventOpenPlace(e.placeName),
                    onTap: placeId == null ? null : () => context.push(Routes.place(placeId)),
                  ),
                  // Tasarımda (G2) ücret satırı yok: yalnız ücretli ya da ücret notu olan etkinlikte çizilir.
                  if (e.price > 0 || (e.priceNote ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    EventInfoRow(icon: EventIcons.ticket, title: e.price == 0 ? l.eventFree : Fmt.currency(e.price), subtitle: e.priceNote),
                  ],
                  const SizedBox(height: 12),
                  EventInfoRow(icon: EventIcons.age, title: _age(context), subtitle: e.ageNote),
                  if (e.registration != null) EventRegistrationBox(status: e.registration!),
                  if (e.capacity > 0) ...[const SizedBox(height: 16), EventCapacityBox(event: e)],
                  if (e.quota != null) ...[const SizedBox(height: 16), EventQuotaNote(quota: e.quota!)],
                  if (e.program.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Semantics(header: true, child: Text(l.eventProgramTitle, style: AppTypography.display(20, color: p.ink))),
                    const SizedBox(height: 6),
                    Text(e.program, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.55, color: p.mut)),
                  ],
                  ProgramLessonsSection(programId: e.id),
                  ProgramPeriodsSection(programId: e.id, seriesId: e.seriesId),
                  RatingsSection(target: RatingTarget.program, targetId: e.id),
                  const FaqSection(category: FaqCategory.event, padding: EdgeInsets.only(top: 24)),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(height: 270, radius: 0),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 22, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 180, height: 28, radius: 14),
                    SizedBox(height: 16),
                    SkeletonBox(width: 260, height: 30),
                    SizedBox(height: 20),
                    SkeletonBox(height: 44, radius: 14),
                    SizedBox(height: 12),
                    SkeletonBox(height: 44, radius: 14),
                    SizedBox(height: 12),
                    SkeletonBox(height: 44, radius: 14),
                    SizedBox(height: 16),
                    SkeletonBox(height: 110, radius: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

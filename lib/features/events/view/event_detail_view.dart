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
import '../../../data/models/services/program_application.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../l10n/l10n.dart';
import '../../catalog/widgets/program_lessons_section.dart';
import '../../faq/widgets/faq_section.dart';
import '../../ratings/widgets/ratings_section.dart';
import '../../services/apply/view_model/application_form_view_model.dart';
import '../../services/series/widgets/program_periods_section.dart';
import '../../services/widgets/services_icons.dart';
import '../../services/widgets/svc_navigation.dart';
import '../view_model/event_detail_view_model.dart';
import '../widgets/cover_overlay.dart';
import '../widgets/event_apply_bar.dart';
import '../widgets/event_cover.dart';
import '../widgets/event_facts.dart';
import '../widgets/event_format.dart';
import '../widgets/event_info_sections.dart';
import '../widgets/event_registration_box.dart';
import '../widgets/events_icons.dart';
import '../widgets/payment_notice.dart';
import '../widgets/sport_photos.dart';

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
  /// [groupId]: program sayfasında dokunulan grup, başvuruda hazır seçili gelir.
  Future<void> _apply(BuildContext context, EventDetailViewModel vm, {String? groupId}) async {
    if (!vm.canApply) return;
    if (vm.opensSessions) {
      openSessions(context, vm.programId);
      return;
    }
    final l = context.l10n;
    final args = ApplicationFormArgs(
      programId: vm.programId,
      source: ApplySource.event,
      waitlistMode: vm.waitlistMode,
      groupId: groupId,
    );
    vm.setApplying(value: true);
    final result = await context.push<EventApplyResult>(Routes.apply(vm.programId), extra: args);
    if (vm.isDisposed) return;
    vm.setApplying(value: false);
    if (result == null || !context.mounted) return;
    final outcome = vm.applied(result);
    if (outcome == null) return;
    // Başvurularım Profil sekmesinin içinde: tam ekran detaydan `push` sekme kabuğunu kök yığına ikinci kez koyar
    // (aynı sayfa anahtarı, Navigator assert'i); `go` sekmeye geçer.
    void toApplications() {
      if (context.mounted) context.go(Routes.applications);
    }

    // Ödeme sonuçları renkli, kapatılabilir bildirimle; ödeme bekliyorsa son ödeme saati yazar.
    switch (outcome.kind) {
      case EventApplyKind.paymentPending:
        final by = outcome.payBy;
        PaymentNotice.show(
          context,
          tone: PaymentNoticeTone.waiting,
          title: l.eventPayPendingTitle,
          body: by == null
              ? l.eventPayPendingSoon
              : l.eventPayPendingBy(Fmt.time(by.toLocal(), Localizations.localeOf(context).toString())),
          detail: outcome.message,
          actionLabel: l.eventPayGo,
          onAction: toApplications,
        );
      case EventApplyKind.paymentProcessing:
        PaymentNotice.show(
          context,
          tone: PaymentNoticeTone.checking,
          title: l.eventPayCheckingTitle,
          body: l.eventPayCheckingBody,
          actionLabel: l.svcAppsTitle,
          onAction: toApplications,
        );
      case EventApplyKind.failed:
        PaymentNotice.show(
          context,
          tone: PaymentNoticeTone.failed,
          title: l.eventPayFailedTitle,
          body: l.eventPayFailedBody,
          detail: outcome.message,
        );
      case EventApplyKind.waitlisted || EventApplyKind.applied:
        final text = outcome.kind == EventApplyKind.waitlisted
            ? outcome.message ?? l.eventWaitlisted
            : outcome.message ?? l.eventApplied;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(text)));
    }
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
    return Scaffold(
      backgroundColor: p.sf,
      body: Column(
        children: [
          Expanded(
            child: _HeaderOverlay(
              title: data == null ? '' : EventFormat.shortTitle(data.title, data.placeName),
              leading: CoverIconButton(
                icon: AppIcons.back,
                semanticLabel: l.commonBack,
                onPressed: () => context.canPop() ? context.pop() : context.go(Routes.events),
              ),
              trailing: data == null
                  ? null
                  : CoverIconButton(icon: EventIcons.share, iconSize: 20, semanticLabel: l.commonShare, onPressed: () => _share(context, data)),
              child: ViewStateBuilder<EventDetail>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const _DetailSkeleton(),
                builder: (context, e, {required offline}) => _Content(
                  event: e,
                  offline: offline,
                  onPickGroup: vm.canApply && !vm.opensSessions
                      ? (g) => AuthGate.guard(context, () => _apply(context, vm, groupId: g.id), title: l.eventGuestTitle)
                      : null,
                ),
              ),
            ),
          ),
          if (data != null)
            EventApplyBar(
              cta: vm.cta,
              busy: vm.applying,
              onApply: () => AuthGate.guard(context, () => _apply(context, vm), title: l.eventGuestTitle),
              onCalendar: () => _addToCalendar(context, data),
              // Çok günlü programda (spor okulu, kurs) tek takvim kaydı anlamsız: yerine ücret.
              leading: _multiDay(data) ? EventPriceLabel(price: data.price) : null,
            ),
        ],
      ),
    );
  }
}

/// Kapak üstünde geri / paylaş düğmeleri; sayfa kapağı geçince arkası dolar ve kısa başlık belirir (başlık düğmelerin
/// altından geçmesin).
class _HeaderOverlay extends StatefulWidget {
  const _HeaderOverlay({required this.child, required this.title, required this.leading, this.trailing});

  final Widget child, leading;
  final Widget? trailing;
  final String title;

  @override
  State<_HeaderOverlay> createState() => _HeaderOverlayState();
}

class _HeaderOverlayState extends State<_HeaderOverlay> {
  bool _solid = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final solid = n.metrics.pixels > 150;
    if (solid != _solid) setState(() => _solid = solid);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.child)),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedContainer(
            duration: AppDurations.chip,
            padding: EdgeInsets.fromLTRB(12, top + 8, 12, 8),
            decoration: BoxDecoration(
              color: _solid ? p.sf : p.sf.withValues(alpha: 0),
              border: Border(bottom: BorderSide(color: _solid ? p.line : p.line.withValues(alpha: 0))),
            ),
            child: Row(
              children: [
                widget.leading,
                const SizedBox(width: 10),
                // Başlık yalnız doluyken ağaçta: kapak görünürken sayfadaki başlıkla ikinci kez okunmasın.
                Expanded(
                  child: AnimatedSwitcher(
                    duration: AppDurations.chip,
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                    child: _solid
                        ? ExcludeSemantics(
                            key: const ValueKey('title'),
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 10),
                widget.trailing ?? const SizedBox(width: 44),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

bool _multiDay(EventDetail e) {
  final end = e.endsAt;
  return end != null && (end.year != e.startsAt.year || end.month != e.startsAt.month || end.day != e.startsAt.day);
}

class _Content extends StatelessWidget {
  const _Content({required this.event, required this.offline, this.onPickGroup});

  final EventDetail event;
  final bool offline;

  /// Gruba dokununca o grupla başvuru; başvuru açık değilse null (gruplar yalnız bilgi).
  final ValueChanged<ApplicationGroup>? onPickGroup;

  /// Son başvuru: etkinlikte verilen tarih, programda satış kapanışı (gece yarısı kapanıyorsa bir önceki gün).
  /// Kayıt açık değilse ya da tarih geçtiyse gösterilmez.
  DateTime? _deadline() {
    final r = event.registration;
    if (r != null && r.code != RegistrationCode.open) return null;
    final d = event.applyDeadline ?? r?.salesEnd?.toLocal();
    if (d == null || d.isBefore(DateTime.now())) return null;
    return d.hour == 0 && d.minute == 0 && event.applyDeadline == null ? d.subtract(const Duration(minutes: 1)) : d;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final e = event;
    final deadline = _deadline();
    final placeId = e.placeId;
    final photo = SportPhotos.of(sport: e.sport, icon: e.icon, cover: e.cover);
    final drawn = e.coverUrl == null && photo == null;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EventCover(
            cover: e.cover,
            icon: e.icon,
            tone: e.tone,
            url: e.coverUrl,
            iconPath: e.sport.isEmpty ? null : SvcIcons.of(e.sport),
            photo: photo,
            overlay: drawn
                ? null
                : CoverOverlay(
                    sport: e.sport,
                    placeName: e.placeName,
                    placeId: placeId,
                    onPlace: placeId == null ? null : () => context.push(Routes.place(placeId)),
                  ),
            height: drawn ? 230 : 250,
          ),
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
                  const SizedBox(height: 14),
                  // Tesis adı başlıktan atılır (yer satırında yazıyor); üst dönem altında.
                  Semantics(
                    header: true,
                    child: Text(EventFormat.shortTitle(e.title, e.placeName), style: AppTypography.display(26, height: 1.12, color: p.ink)),
                  ),
                  if (e.termGroup.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(e.termGroup, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
                  ],
                  const SizedBox(height: 18),
                  if (deadline != null) ...[EventDeadlineStrip(deadline: deadline), const SizedBox(height: 12)],
                  EventFactsCard(
                    event: e,
                    showCapacity: e.attendees.isEmpty,
                    onPlace: placeId == null ? null : () => context.push(Routes.place(placeId)),
                  ),
                  if (e.registration != null) EventRegistrationBox(status: e.registration!),
                  if (e.capacity > 0 && e.attendees.isNotEmpty) ...[const SizedBox(height: 16), EventCapacityBox(event: e)],
                  if (e.quota != null) ...[const SizedBox(height: 16), EventQuotaNote(quota: e.quota!)],
                  if (e.groups.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    EventGroupsSection(groups: e.groups, onPick: onPickGroup),
                  ],
                  if (e.program.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Semantics(header: true, child: Text(l.eventProgramTitle, style: AppTypography.display(20, color: p.ink))),
                    const SizedBox(height: 6),
                    Text(e.program, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.55, color: p.mut)),
                  ],
                  ProgramLessonsSection(programId: e.id, groups: e.groups),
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

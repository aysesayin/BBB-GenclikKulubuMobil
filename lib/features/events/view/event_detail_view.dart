import 'dart:async';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/base/base_view.dart';
import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/services/device_calendar.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/profile/my_rating.dart';
import '../../../data/models/services/program_conditions.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../data/repositories/cart_repository.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/facility_repository.dart';
import '../../../l10n/l10n.dart';
import '../../catalog/widgets/program_lessons_section.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../faq/widgets/faq_section.dart';
import '../../ratings/widgets/ratings_section.dart';
import '../../services/apply/widgets/missing_parts.dart';
import '../../services/selection/view_model/program_selection_view_model.dart';
import '../../services/selection/widgets/program_selection_section.dart';
import '../../services/selection/widgets/session_day_picker.dart';
import '../../services/series/widgets/program_periods_section.dart';
import '../../services/session/view_model/session_view_model.dart';
import '../../services/widgets/document_review_notice.dart';
import '../../services/widgets/registration_notice.dart';
import '../../services/widgets/registration_result_sheet.dart';
import '../../services/widgets/services_icons.dart';
import '../view_model/event_detail_view_model.dart';
import '../view_model/weekly_program.dart';
import '../widgets/cover_overlay.dart';
import '../widgets/event_apply_bar.dart';
import '../widgets/event_cover.dart';
import '../widgets/event_facts.dart';
import '../widgets/event_format.dart';
import '../widgets/event_info_sections.dart';
import '../widgets/events_icons.dart';
import '../widgets/payment_notice.dart';
import '../widgets/program_detail_parts.dart';
import '../widgets/program_weekly_section.dart';
import '../widgets/sport_photos.dart';

/// G2 · Etkinlik / program detayı (tam ekran), açık tema şablonu Ş1: kapak, kayıt durumu (G1 sayaç ya da U5 engel
/// kartı), özet, seçim (site `ProgramSatinAlma`: kimin için, seans, "SEÇİMİN" özeti ve indirimli ücret), "Ayrıntılar".
/// Kaydol → başvuru ekranı seçimi yeniden sormaz. Kayıt kapalıyken ve çocuk oturumunda seanslar yalnız gösterilir.
class EventDetailView extends StatelessWidget {
  const EventDetailView({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => EventDetailViewModel(sl<EventRepository>(), id, audience: _audience, selection: _selection)..load(),
        // Seçim yapılmadan "Kaydol"a basılınca sayfa seans seçimine kayar.
        child: Provider(create: (_) => ApplyTargets(), child: const _Body()),
      );

  static bool get _isChild => sl.isRegistered<ChildAccessController>() && sl<ChildAccessController>().isChild;

  /// Sayfadaki seçim; çocuk oturumunda yok (kayıt veliye ait).
  static ProgramSelectionViewModel? _selection(EventDetail d) {
    if (_isChild) return null;
    final facility = sl<FacilityRepository>(), cart = sl<CartRepository>();
    return ProgramSelectionViewModel(
      facility,
      cart,
      programId: d.id,
      price: d.price,
      guest: !sl<SessionController>().isAuthenticated,
      staffOnly: d.registration?.staffOnly ?? false,
      sessions: d.sessionSale ? SessionViewModel(facility, itemId: d.id, cart: cart, range: _saleRange(d)) : null,
    );
  }

  /// Tenisin spor dalı (canlı `sporDaliSlug`).
  static const _tennis = 'tenis';

  /// Seansla satılan programın gün şeridi: panelde tanımlı satış ufku kadar; tanımsızsa tenis kortunda 14, diğerlerinde
  /// 7 gün (site `GunlukSeansSeridi`).
  static SessionRange _saleRange(EventDetail d) => SessionViewModel.saleRange(
    starts: d.startsAt.toLocal(),
    ends: d.endsAt?.toLocal(),
    horizon: d.saleHorizonDays ?? (d.sport == _tennis ? SessionViewModel.tennisHorizon : SessionViewModel.defaultHorizon),
    now: DateTime.now(),
  );

  /// Personele özel programda kişinin (kendisi için) şartları: misafirde ve çocuk oturumunda istek yok (çocukta kayıt
  /// veliye ait, düğme zaten yok).
  static Future<ApiResult<ProgramConditions>>? _audience(String programId) {
    final session = sl<SessionController>();
    final user = session.user;
    if (!session.isAuthenticated || user == null) return null;
    if (_isChild) return null;
    return sl<FacilityRepository>().programConditions(programId, participantId: user.id);
  }
}

class _Body extends StatelessWidget {
  const _Body();

  /// Kaydol: sayfadaki seçimi başvuru bilgileri ekranına (hizmet özeti, form, onay, beyan) taşır; başarıda sonuçla döner.
  /// Seans seçilmediyse ekran açılmaz, seçim yeri işaretlenip gösterilir.
  Future<void> _apply(BuildContext context, EventDetailViewModel vm) async {
    if (!vm.canApply) return;
    final selection = vm.selection;
    if (selection == null) return;
    // Misafir sayfada giriş yaptı: önce kimin için kaydolacağını seçer.
    if (selection.guest) return vm.restartSelection();
    if (selection.needsChoice) {
      final targets = context.read<ApplyTargets>();
      selection.revealMissing();
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => unawaited(targets.reveal(programChoiceTarget, alignment: .2)))
        ..ensureVisualUpdate();
      return;
    }
    final args = selection.args(waitlistMode: vm.waitlistMode);
    if (args == null) return;
    final l = context.l10n;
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
        // Kayıt kapandı: banka reddi değil (o ödeme ekranında yeniden denenir), ödeme süresi doldu (site metni).
        PaymentNotice.show(
          context,
          tone: PaymentNoticeTone.failed,
          title: l.eventPayFailedTitle,
          body: l.svcPayExpired,
          detail: outcome.message == l.svcPayExpired ? null : outcome.message,
        );
      case EventApplyKind.documentReview:
        showDocumentReviewNotice(
          context,
          program: vm.state.dataOrNull?.title ?? '',
          paid: outcome.paymentAfterReview,
          onApplications: toApplications,
        );
      case EventApplyKind.waitlisted || EventApplyKind.applied:
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        unawaited(
          showRegistrationResult(
            context,
            kind: outcome.kind == EventApplyKind.waitlisted ? RegistrationResultKind.waitlist : RegistrationResultKind.done,
            program: vm.state.dataOrNull?.title ?? '',
            onApplications: toApplications,
          ),
        );
    }
  }

  void _share(BuildContext context, EventDetail e) {
    final text = context.l10n.eventShareText(e.title, ApiEndpoints.eventShareLink(e.id));
    SharePlus.instance.share(ShareParams(text: text));
  }

  /// Bitiş bilinmiyorsa 2 saat varsayılır.
  void _addToCalendar(BuildContext context, EventDetail e) => _calendar(
        context,
        Event(
          title: e.title,
          location: e.placeName.isEmpty ? null : e.placeName,
          startDate: e.startsAt,
          endDate: e.endsAt != null && e.endsAt!.isAfter(e.startsAt) ? e.endsAt! : e.startsAt.add(const Duration(hours: 2)),
        ),
      );

  static void _calendar(BuildContext context, Event event) =>
      addToDeviceCalendar(context, event, failureMessage: context.l10n.eventCalendarFailed);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<EventDetailViewModel>();
    final data = vm.state.dataOrNull;
    final selection = vm.selection;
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
              // 404: program yok, yayından kalktı ya da kişiye görünmüyor (personele özel program, mobil-program-kayit §7).
              // Hepsi aynı "Program bulunamadı"; programın personele özel olduğu söylenmez (varlığını açıklardı).
              child: switch (vm.state) {
                ViewError(error: NotFoundException(), cached: null) => EmptyState(
                  mood: MascotMood.surprised,
                  title: l.pprNotFoundTitle,
                  message: l.pprNotFoundBody,
                  ctaLabel: l.commonBack,
                  onCta: () => context.canPop() ? context.pop() : context.go(Routes.events),
                ),
                final state => ViewStateBuilder<EventDetail>(
                  state: state,
                  onRetry: vm.load,
                  skeleton: (_) => const _DetailSkeleton(),
                  builder: (context, e, {required offline}) => _Content(event: e, offline: offline),
                ),
              },
            ),
          ),
          if (data != null)
            EventApplyBar(
              cta: vm.barCta,
              busy: vm.applying,
              // Misafirde düğme girişe götürür; seansla satılan programın satılabilir günü yoksa girişin de anlamı yok.
              enabled: selection == null ||
                  (selection.guest ? !(selection.sessions?.noSaleDays ?? false) : selection.canContinue),
              onApply: () => AuthGate.guard(context, () => _apply(context, vm), title: l.eventGuestTitle),
              onCalendar: () => _addToCalendar(context, data),
              // Seansla satılan programda seçilen gün, saat ve ücret; çok günlü programda (spor okulu, kurs) tek takvim
              // kaydı anlamsız: yerine ücret.
              leading: switch (selection) {
                final s? when s.sessionSale => SessionChoiceLabel(vm: s),
                _ when _multiDay(data) => EventPriceLabel(price: selection?.finalFee ?? data.price),
                _ => null,
              },
              label: switch (selection) {
                final s? when s.sessionSale => s.slot == null ? l.gsPickTime : l.gsContinue,
                _ => null,
              },
              // Çocuk oturumunda başvuru veliye ait (sunucu 403 `cocuk.veli_gerekli`): düğme yok.
              showApply: !ChildAccessScope.of(context).isChild,
              action: vm.action,
              price: selection?.finalFee ?? data.price,
              opensLabel: switch (data.registration?.salesStart) {
                final d? => l.pbCtaOpensAt(Fmt.pattern('d MMM HH:mm', Localizations.localeOf(context).toString()).format(d.toLocal())),
                null => null,
              },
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
                        Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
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
  const _Content({required this.event, required this.offline});

  final EventDetail event;
  final bool offline;

  /// Son başvuru: etkinlikte verilen tarih, programda satış kapanışı (gece yarısı kapanıyorsa bir önceki gün).
  /// Kayıt açık değilse ya da tarih geçtiyse gösterilmez.
  DateTime? _deadline() {
    final r = event.registration;
    if (r != null && r.code != RegistrationCode.open) return null;
    final d = event.applyDeadline ?? r?.salesEnd?.toLocal();
    if (d == null || d.isBefore(DateTime.now())) return null;
    return d.hour == 0 && d.minute == 0 && event.applyDeadline == null ? d.subtract(const Duration(minutes: 1)) : d;
  }

  /// Boş yer: seanslıda seansların toplamı, değilse kontenjandan kalan; bilinmiyorsa null.
  int? _spots() {
    final e = event;
    if (e.groups.isNotEmpty) {
      final left = e.groups.fold<int>(0, (sum, g) => sum + (g.left > 0 ? g.left : 0));
      return left > 0 ? left : null;
    }
    if (e.capacity <= 0) return null;
    final left = e.capacity - e.attendeeCount;
    return left > 0 ? left : null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<EventDetailViewModel>();
    final e = event;
    final cta = vm.cta;
    final selection = vm.selection;
    final placeId = e.placeId;
    final openPlace = placeId == null ? null : () => context.push(Routes.place(placeId));
    final photo = SportPhotos.of(sport: e.sport, icon: e.icon, cover: e.cover, category: e.categoryLabel);
    final drawn = e.coverUrl == null && photo == null;
    final blocked = const {
      EventCta.full,
      EventCta.closed,
      EventCta.salesEnded,
      EventCta.started,
      EventCta.invited,
      EventCta.quotaBlocked,
      EventCta.staffOnly,
    }.contains(cta);
    final status = _status(context, vm, cta);
    final hasDetails = e.program.isNotEmpty || e.placeName.isNotEmpty;
    Widget fold(String title, Widget child) => DetailFold(title: title, child: child);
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
            overlay: drawn ? null : CoverOverlay(sport: e.sport, placeName: e.placeName, placeId: placeId, onPlace: openPlace),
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
                  if (e.sitePath case final path?) PageTopSlider(path, margin: const EdgeInsets.only(bottom: 16)),
                  if (offline) const Padding(padding: EdgeInsets.only(bottom: 16), child: OfflineBanner(margin: EdgeInsets.zero)),
                  EventChips(event: e),
                  const SizedBox(height: 14),
                  // Tesis adı başlıktan atılır (kapakta ve "Tesis ve ulaşım"da yazıyor); üst dönem altında.
                  Semantics(
                    header: true,
                    child: Text(EventFormat.shortTitle(e.title, e.placeName), style: AppTypography.display(26, height: 1.12, color: p.ink)),
                  ),
                  if (e.termGroup.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(e.termGroup, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
                  ],
                  if (status != null) ...[const SizedBox(height: 14), status],
                  // Başvurulamıyorsa diğer dönemler engel kartının hemen altında (sonraki adım).
                  if (blocked) ProgramPeriodsSection(programId: e.id, seriesId: e.seriesId, padding: const EdgeInsets.only(top: 16)),
                  const SizedBox(height: 18),
                  EventFactsCard(event: e),
                  if (e.capacity > 0 && e.attendees.isNotEmpty) ...[const SizedBox(height: 16), EventCapacityBox(event: e)],
                  if (e.quota != null && cta != EventCta.quotaBlocked) ...[const SizedBox(height: 16), EventQuotaNote(quota: e.quota!)],
                  if (selection != null) ...[
                    const SizedBox(height: 24),
                    ProgramSelectionSection(vm: selection),
                  ] else if (e.groups.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    EventGroupsSection(groups: e.groups),
                  ],
                  // Seansla satılan programda saatler gün seçiminde; haftalık tablo aynı saatleri ikinci kez yazardı.
                  if (WeeklyProgram.rows(e).isNotEmpty && !(selection?.sessionSale ?? false)) ...[
                    const SizedBox(height: 24),
                    ProgramWeeklySection(event: e, open: vm.weeklyOpen, onToggle: vm.toggleWeekly),
                  ],
                  if (selection?.sessions case final sessions?) ...[
                    const SizedBox(height: 24),
                    ProgramSessionPicker(vm: selection!, sessions: sessions),
                  ],
                  // Seansla satılan programda seçim ve ücret alt çubukta ([SessionChoiceLabel]).
                  if (selection != null && !selection.sessionSale) ...[
                    const SizedBox(height: 24),
                    ProgramSelectionSummary(vm: selection, title: EventFormat.shortTitle(e.title, e.placeName)),
                  ],
                  if (hasDetails) ...[
                    const SizedBox(height: 20),
                    Semantics(header: true, child: Text(l.pbDetails, style: AppTypography.display(20, color: p.ink))),
                    const SizedBox(height: 10),
                  ] else
                    const SizedBox(height: 16),
                  if (e.program.isNotEmpty)
                    DetailFold(
                      title: l.pbAbout,
                      child: Text(e.program, style: AppTypography.body(14, weight: FontWeight.w600, height: 1.55, color: p.ink)),
                    ),
                  if (e.placeName.isNotEmpty)
                    DetailFold(title: l.pbPlace, child: EventPlaceRow(name: e.placeName, note: e.placeNote, onTap: openPlace)),
                  ProgramLessonsSection(programId: e.id, groups: e.groups, fold: fold),
                  if (!blocked) ProgramPeriodsSection(programId: e.id, seriesId: e.seriesId, fold: fold),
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

  /// Kayıt durumu: açıkken tek satır, açılmadıysa büyük sayaç (G1), kapalıysa neden ve sonraki adım (U5).
  Widget? _status(BuildContext context, EventDetailViewModel vm, EventCta cta) {
    final p = context.palette;
    final l = context.l10n;
    final e = event;
    final r = e.registration;
    ProgramBlockCard block(String tag, String title, Color color, {String? body, String icon = AppIcons.lock}) =>
        ProgramBlockCard(tag: tag, title: title, body: body, color: color, icon: icon);
    return switch (cta) {
      EventCta.apply => ProgramStatusLine(deadline: _deadline(), spots: _spots()),
      EventCta.waitlist => ProgramStatusLine(deadline: _deadline(), waitlist: true),
      EventCta.notYetOpen when r != null && r.counting => RegistrationCountdownCard(
        opensAt: r.opensAt!,
        exhausted: vm.registrationExhausted,
        onRefresh: vm.refreshRegistration,
        onOpened: () => _opened(context, vm),
        onCalendar: r.salesStart == null
            ? null
            : () => _Body._calendar(
                context,
                Event(
                  title: l.pbOpeningCalendarTitle(EventFormat.shortTitle(e.title, e.placeName)),
                  location: e.placeName.isEmpty ? null : e.placeName,
                  startDate: r.salesStart!.toLocal(),
                  endDate: r.salesStart!.toLocal().add(const Duration(minutes: 30)),
                ),
              ),
      ),
      EventCta.notYetOpen => block(
        l.pbTagClosed,
        r == null ? l.kytNotYetOpen : (registrationReason(context, r) ?? l.kytNotYetOpen),
        p.teal,
        icon: AppIcons.clock,
      ),
      EventCta.full => block(l.pbTagFull, l.pbFullTitle, p.warningText, icon: EventIcons.age),
      EventCta.closed => block(l.pbTagClosed, l.kytClosed, p.mut),
      EventCta.salesEnded => block(l.pbTagEnded, l.kytSalesEnded, p.mut),
      EventCta.started => block(l.pbTagStarted, l.kytProgramStarted, p.mut),
      EventCta.invited => block(l.pbTagInvited, l.pbInvitedTitle, p.purT, body: l.kytInvited, icon: AppIcons.info),
      EventCta.quotaBlocked => block(
        l.pbTagQuota,
        (e.quota?.title ?? '').isEmpty ? l.eventQuotaBlockedCta : e.quota!.title,
        p.teal,
        body: e.quota?.message,
        icon: EventIcons.alert,
      ),
      // Açıklama kayıt düğmesinin yerinde (alt çubuk); burada ikinci kez yazılmaz.
      EventCta.applied || EventCta.waitlisted || EventCta.staffOnly => null,
    };
  }

  /// Sayaç sıfırlandı: program yeniden okunur, kayıt açıldıysa ekran okuyucuya duyurulur.
  Future<void> _opened(BuildContext context, EventDetailViewModel vm) async {
    final text = context.l10n.kytOpened;
    final view = View.of(context);
    final dir = Directionality.of(context);
    if (await vm.registrationTick()) SemanticsService.sendAnnouncement(view, text, dir);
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

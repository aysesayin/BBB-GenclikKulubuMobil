import 'dart:async';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/profile/my_rating.dart';
import '../../../data/models/services/program_application.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../data/repositories/event_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../l10n/l10n.dart';
import '../../catalog/widgets/program_lessons_section.dart';
import '../../faq/widgets/faq_section.dart';
import '../../ratings/widgets/ratings_section.dart';
import '../../services/apply/view_model/application_form_view_model.dart';
import '../../services/series/widgets/program_periods_section.dart';
import '../../services/widgets/registration_notice.dart';
import '../../services/widgets/services_icons.dart';
import '../../services/widgets/svc_navigation.dart';
import '../view_model/apply_people_view_model.dart';
import '../view_model/event_detail_view_model.dart';
import '../widgets/add_child_sheet.dart';
import '../widgets/apply_who_sheet.dart';
import '../widgets/cover_overlay.dart';
import '../widgets/event_apply_bar.dart';
import '../widgets/event_cover.dart';
import '../widgets/event_facts.dart';
import '../widgets/event_format.dart';
import '../widgets/event_info_sections.dart';
import '../widgets/events_icons.dart';
import '../widgets/payment_notice.dart';
import '../widgets/program_detail_parts.dart';
import '../widgets/sport_photos.dart';

/// G2 · Etkinlik / program detayı (tam ekran), açık tema şablonu Ş1: kapak, kayıt durumu (G1 sayaç ya da U5 engel
/// kartı), yaş uyarısı (B: aile satırları), özet, seanslar, "Ayrıntılar". Başvur → önce kişi ("Kimin için?", U3/U7),
/// sonra seans (birkaçı uyuyorsa aynı pencerede); oradan çocuk ekleme (U8) ve eklenen çocukla geri dönüş (U9).
class EventDetailView extends StatelessWidget {
  const EventDetailView({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => EventDetailViewModel(sl<EventRepository>(), id)..load()),
          // Kişi ve çocukları yalnız oturum açıkken okunur (sağlayıcı ilk okunduğunda kurulur).
          ChangeNotifierProvider(create: (_) => ApplyPeopleViewModel(sl<ProfileRepository>())),
        ],
        child: const _Body(),
      );
}

/// Kişinin kendi adına başvurup başvuramayacağı ve çocuklarının durumu (yaş kuralına göre).
class _Family {
  const _Family({this.self, this.selfFit, this.kids = const [], this.fits = const {}});

  static _Family of(EventDetail e, ApplyPeopleViewModel? vm) {
    final people = vm?.people ?? const <ApplyPerson>[];
    if (people.isEmpty) return const _Family();
    final fits = {for (final p in people) p.id: ProgramAgeRule.of(e, p)};
    final self = vm!.self;
    return _Family(self: self, selfFit: self == null ? null : fits[self.id], kids: vm.children, fits: fits);
  }

  final ApplyPerson? self;
  final PersonFit? selfFit;
  final List<ApplyPerson> kids;
  final Map<String, PersonFit> fits;

  bool get loaded => self != null || kids.isNotEmpty;

  List<ApplyPerson> get fittingKids => kids.where((k) => fits[k.id]!.ok).toList();

  /// Yaşı bilinen kişi programa uymuyor.
  bool get selfBlocked => self?.age != null && selfFit != null && !selfFit!.ok;

  /// "Kimin için?" sorulmalı mı: seçilecek çocuk var, kişi kendi adına başvuramıyor ya da kişiye birkaç seans uyuyor.
  bool get needsChoice => kids.isNotEmpty || selfBlocked || (selfFit?.groups.length ?? 0) > 1;

  /// Seans kartındaki "Uygun: Sen, Elif" (yaşı bilinen ve o seansa uyanlar).
  String? fitsFor(AppLocalizations l, ApplicationGroup g) {
    final names = [
      for (final p in [?self, ...kids])
        if (p.age != null && fits[p.id]!.fit == AgeFit.fits && fits[p.id]!.groups.contains(g)) p.child ? p.name : l.pbYou,
    ];
    return names.isEmpty ? null : l.pbGroupFitsFor(names.join(', '));
  }
}

class _Body extends StatelessWidget {
  const _Body();

  /// Başvur: önce kişi, sonra seans. Kişi ve çocukları biliniyorsa ve seçim gerekiyorsa "Kimin için?" (U3 / U7);
  /// seans kişiye göre aynı pencerede seçilir. Oradan ya da sayfadaki uyarıdan ([addFirst]) "Çocuğunu ekle" → ekleme
  /// penceresi (U8) → liste yenilenir, pencere eklenen çocuk seçili ve yeşil uyarıyla yeniden açılır (U9). Kayıt henüz
  /// açık değilse çocuk yine eklenir; başvuru kayıt açılınca.
  Future<void> _start(BuildContext context, EventDetailViewModel vm, ApplyPeopleViewModel? people, {bool addFirst = false}) async {
    final e = vm.state.dataOrNull;
    if (e == null || (!vm.canApply && !addFirst)) return;
    final family = _Family.of(e, people);
    if (!addFirst && (vm.opensSessions || people == null || !family.needsChoice)) {
      return _apply(context, vm, groupId: family.selfFit?.group?.id);
    }
    if (people == null) return;
    String? addedId;
    var add = addFirst;
    while (true) {
      if (add) {
        final before = people.children.map((c) => c.id).toSet();
        final added = await addChildForProgram(context, e);
        if (added == null || !context.mounted) return;
        await people.refresh();
        if (!context.mounted) return;
        // Eklenen çocuk: sunucunun döndürdüğü, yoksa listede yeni görünen.
        addedId = added.child?.id ?? people.children.where((k) => !before.contains(k.id)).firstOrNull?.id;
        if (!vm.canApply || vm.opensSessions) return;
      }
      final choice = await showApplyWhoSheet(context, event: e, people: people.people, addedId: addedId);
      if (choice == null || !context.mounted) return;
      switch (choice) {
        case WhoPerson(:final person, :final group):
          return _apply(context, vm, groupId: group?.id, participantId: person.id);
        case WhoAddChild():
          add = true;
      }
    }
  }

  /// Başvuru bilgileri ekranını açar (form, onay, beyan, bekleme onayı); başarıda sonuçla döner. Seans seçilerek
  /// satılan programda (kort kiralama) önce tarih ve saat gerekir: seans ekranı açılır, başvuru oradan sürer.
  /// [groupId]: seçilen seans, [participantId]: "Kimin için?"te seçilen kişi; başvuruda hazır seçili gelir.
  Future<void> _apply(BuildContext context, EventDetailViewModel vm, {String? groupId, String? participantId}) async {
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
      participantId: participantId,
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

  /// Cihaz takvimine ekler: Android'de takvim uygulamasının "yeni etkinlik" ekranı (izin gerekmez), iOS'ta sistem
  /// penceresi (iOS 17+ izinsiz; 15–16'da takvim izni sorulur). Sonuç beklenmez: eklenti iOS 17+'da sonucu hiç
  /// döndürmüyor; yalnız açıkça başarısızsa uyarı çıkar.
  static void _calendar(BuildContext context, Event event) {
    final message = context.l10n.eventCalendarFailed;
    final messenger = ScaffoldMessenger.of(context);
    void failed() => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
    final authed = context.watch<SessionController?>()?.isAuthenticated ?? false;
    final people = authed ? context.watch<ApplyPeopleViewModel>() : null;
    people?.ensureLoaded();
    final data = vm.state.dataOrNull;
    final family = data == null ? const _Family() : _Family.of(data, people);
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
                  family: family,
                  onAddChild: () => _start(context, vm, people, addFirst: true),
                ),
              ),
            ),
          ),
          if (data != null)
            EventApplyBar(
              cta: vm.cta,
              busy: vm.applying,
              onApply: () => AuthGate.guard(context, () => _start(context, vm, people), title: l.eventGuestTitle),
              onCalendar: () => _addToCalendar(context, data),
              // Çok günlü programda (spor okulu, kurs) tek takvim kaydı anlamsız: yerine ücret.
              leading: _multiDay(data) ? EventPriceLabel(price: data.price) : null,
              applyLabel: _applyLabel(l, family),
              opensLabel: switch (data.registration?.salesStart) {
                final d? => l.pbCtaOpensAt(Fmt.pattern('d MMM HH:mm', Localizations.localeOf(context).toString()).format(d.toLocal())),
                null => null,
              },
            ),
        ],
      ),
    );
  }

  /// Kendi adına başvuramayan: uyan çocuğu yoksa "Çocuğunu ekle ve başvur", tek çocuğu uyuyorsa "Elif için başvur".
  static String? _applyLabel(AppLocalizations l, _Family f) {
    if (!f.selfBlocked) return null;
    final kids = f.fittingKids;
    if (kids.isEmpty) return l.pbAddChildAndApply;
    return kids.length == 1 ? l.pbApplyFor(kids.single.name) : null;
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
  const _Content({required this.event, required this.offline, required this.family, required this.onAddChild});

  final EventDetail event;
  final bool offline;
  final _Family family;

  /// Uyarıdaki "Çocuğunu ekle": ekleme penceresi, kayıt açıksa ardından "Kimin için?".
  final VoidCallback onAddChild;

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
    }.contains(cta);
    final status = _status(context, vm, cta);
    final alert = _selfAlert(context, cta);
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
                  if (alert != null) ...[const SizedBox(height: 16), alert],
                  const SizedBox(height: 18),
                  EventFactsCard(event: e),
                  if (e.capacity > 0 && e.attendees.isNotEmpty) ...[const SizedBox(height: 16), EventCapacityBox(event: e)],
                  if (e.quota != null && cta != EventCta.quotaBlocked) ...[const SizedBox(height: 16), EventQuotaNote(quota: e.quota!)],
                  if (e.groups.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    EventGroupsSection(groups: e.groups, fitsFor: family.loaded ? (g) => family.fitsFor(l, g) : null),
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
      EventCta.applied || EventCta.waitlisted => null,
    };
  }

  /// Sayaç sıfırlandı: program yeniden okunur, kayıt açıldıysa ekran okuyucuya duyurulur.
  Future<void> _opened(BuildContext context, EventDetailViewModel vm) async {
    final text = context.l10n.kytOpened;
    final view = View.of(context);
    final dir = Directionality.of(context);
    if (await vm.registrationTick()) SemanticsService.sendAnnouncement(view, text, dir);
  }

  /// B · Belirgin yaş uyarısı: kişi kendi adına başvuramıyorsa (yaşı programa uymuyor) kırmızı başlık, programın yaş
  /// aralığı ve aile satırları (sen kırmızı, uyan çocuk yeşil seansıyla), altında her zaman "Çocuğunu ekle".
  Widget? _selfAlert(BuildContext context, EventCta cta) {
    if (!family.selfBlocked || !const {EventCta.apply, EventCta.waitlist, EventCta.notYetOpen}.contains(cta)) return null;
    final l = context.l10n;
    final fit = family.selfFit!;
    final rows = [for (final p in [family.self!, ...family.kids]) (p, family.fits[p.id]!)];
    return ProgramAlert(
      title: l.pbSelfBlockedTitle,
      body: [l.pbProgramAges(ageSpan(l, fit.min, fit.max)), if (family.fittingKids.isEmpty) l.pbAddChildHint].join(' '),
      footer: FamilyFitRows(people: rows, onAddChild: onAddChild),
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

import 'dart:async';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/services/program_conditions.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../data/repositories/event_repository.dart';
import '../../services/registration_refresher.dart';
import '../../services/selection/view_model/program_selection_view_model.dart';

/// Alt CTA'nın durumu. [notYetOpen]…[invited]: sunucunun kayıt kodu (`kayitDurumu.kod`); [closed] KAPALI ya da kod
/// gelmeyen eski yanıtta kapalı. [staffOnly]: personele özel programda kişi hedef kitlede değil (düğme yerine açıklama).
enum EventCta { apply, applied, waitlist, waitlisted, full, closed, quotaBlocked, notYetOpen, salesEnded, started, invited, staffOnly }

/// Kişinin (kendisi için) katılım şartları; misafirde ve çocuk oturumunda null döner (istek atılmaz).
typedef AudienceCheck = Future<ApiResult<ProgramConditions>>? Function(String programId);

/// [paymentPending]: kayıt oluştu, ödeme yapılmadı (Başvurularım'dan ödenir). [paymentProcessing]: ödeme sayfası açıldı,
/// sonuç henüz kesinleşmedi. [failed]: ödeme reddedildi, kayıt iptal edildi (başvurulmamış sayılır). [documentReview]:
/// kayıt oluştu, belgeleri personel inceliyor; ödemesi belgeler uygun bulununca açılır.
enum EventApplyKind { applied, documentReview, waitlisted, paymentPending, paymentProcessing, failed }

class EventApplyOutcome {
  const EventApplyOutcome(this.kind, {this.message, this.payBy, this.paymentAfterReview = false});

  final EventApplyKind kind;

  /// Sunucu mesajı ("Başvurun alındı…"); ödemede bankanın / sunucunun gerekçesi.
  final String? message;

  /// [EventApplyKind.paymentPending]: son ödeme anı; bilinmiyorsa null.
  final DateTime? payBy;

  /// [EventApplyKind.documentReview]: kayıt ücretli, ödeme incelemeden sonra.
  final bool paymentAfterReview;
}

/// Programın seçim view model'ini kurar; seçim yapılamıyorsa (çocuk oturumu) null.
typedef SelectionFactory = ProgramSelectionViewModel? Function(EventDetail program);

/// G2 · Etkinlik detayı. Kişi ve seans bu sayfada seçilir ([selection]); form, onay, beyan başvuru bilgileri ekranında;
/// sonucu [applied] ile işlenir. Kota/yaş/kontenjan kontrolü sunucudadır.
class EventDetailViewModel extends LoadableViewModel<EventDetail> with RegistrationWatch<EventDetail> {
  EventDetailViewModel(
    this._repo,
    this.eventId, {
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
    AudienceCheck? audience,
    SelectionFactory? selection,
  }) : _clock = clock ?? DateTime.now,
       _audience = audience,
       _createSelection = selection {
    registrationRefresher = RegistrationRefresher<EventDetail>(
      fetch: () => _repo.detail(eventId),
      statusOf: (d) => d.registration,
      withStatus: (d, s) => d.copyWith(registration: s),
      now: _clock,
      delay: delay,
    );
  }

  final EventRepository _repo;
  final String eventId;
  final DateTime Function() _clock;
  final AudienceCheck? _audience;
  final SelectionFactory? _createSelection;
  @override
  late final RegistrationRefresher<EventDetail> registrationRefresher;

  /// Personele özel programda (ortak karar 0078) kişi hedef kitlede değil: karar sunucunun katılım şartlarındaki
  /// `HEDEF_KITLE` maddesi (site `usePersonelDisi`). Yanıt alınamazsa engellenmez; yer tutmada sunucu yine denetler.
  bool _outsideAudience = false;
  bool get outsideAudience => _outsideAudience;

  /// Başvuru ekranı açıkken çift dokunmayı önler.
  bool _applying = false;
  bool get applying => _applying;

  /// Başvuru ekranı açılıyor / kapandı.
  void setApplying({required bool value}) {
    _applying = value;
    notify();
  }

  /// Haftalık program kapalı başlar; kişi "Programı haftalık olarak görmek için tıklayın" ile açar (mobil-program-kayit
  /// §5.4, site `ProgramSatinAlma`). Program başına ayrı VM olduğundan program değişince yine kapalıdır.
  bool _weeklyOpen = false;
  bool get weeklyOpen => _weeklyOpen;

  void toggleWeekly() {
    _weeklyOpen = !_weeklyOpen;
    notify();
  }

  EventCta get cta {
    final d = state.dataOrNull;
    if (d == null) return EventCta.apply;
    if (d.hasApplied) return EventCta.applied;
    if (d.isWaitlisted) return EventCta.waitlisted;
    final r = d.registration;
    // `kayitEylemi: YOK` (ortak karar 0071): vatandaş kendisi kaydolamaz, düğme yok (davetli programla aynı).
    if (r?.action == RegistrationAction.none) return EventCta.invited;
    if (r == null || r.code == RegistrationCode.unknown) {
      final now = _clock();
      // Eski yanıt: canlıda kayıt kapalı (`kayitAlinabilirMi: false`) ya da tarih geçti.
      if (d.applicationStatus == 'closed' || d.isClosed(now) || _ended(d, now)) return EventCta.closed;
    } else if (r.code != RegistrationCode.open) {
      return switch (r.code) {
        RegistrationCode.notYetOpen => EventCta.notYetOpen,
        RegistrationCode.salesEnded => EventCta.salesEnded,
        RegistrationCode.programStarted => EventCta.started,
        RegistrationCode.invited => EventCta.invited,
        _ => EventCta.closed,
      };
    }
    if (_outsideAudience) return EventCta.staffOnly;
    if (d.quota case final q? when !q.eligible) return EventCta.quotaBlocked;
    if (r?.occupancy == Occupancy.full) return EventCta.full;
    if (r?.occupancy == Occupancy.waitlist) return EventCta.waitlist;
    if (d.isFull) return d.waitlistOpen ? EventCta.waitlist : EventCta.full;
    return EventCta.apply;
  }

  /// Etkinlik bitti mi (bitiş, yoksa başlangıç geçti)? Saatsiz tarih (00:00) gün sonuna kadar sürer sayılır.
  static bool _ended(EventDetail d, DateTime now) {
    final e = d.endsAt ?? d.startsAt;
    final end = e.hour == 0 && e.minute == 0 ? e.add(const Duration(days: 1)) : e;
    return now.isAfter(end);
  }

  /// Kayıt düğmesinin eylemi (`kayitEylemi`); ayrıntı yüklenmediyse ya da alan yoksa "Kaydol".
  RegistrationAction get action => state.dataOrNull?.registration?.action ?? RegistrationAction.register;

  bool get canApply => !_applying && (cta == EventCta.apply || cta == EventCta.waitlist);

  /// Başvuruda gönderilen program kimliği: yüklenen detayınki (ekran CMS bağlantısından slug ile açılmış olabilir).
  String get programId => state.dataOrNull?.id ?? eventId;

  // ---- Seçim (kimin için, seans) ----
  ProgramSelectionViewModel? _selection;

  bool get _selectable => state.dataOrNull != null && (cta == EventCta.apply || cta == EventCta.waitlist);

  /// Kayıt açıkken sayfadaki seçim (site `ProgramSatinAlma`); kayıt kapalıyken ya da başvurulmuşken null.
  ProgramSelectionViewModel? get selection => _selectable ? _selection : null;

  /// Seçili kişi personele özel programın hedef kitlesinde değilse düğme yerine açıklama.
  EventCta get barCta => (selection?.outsideAudience ?? false) ? EventCta.staffOnly : cta;

  void _syncSelection() {
    final d = state.dataOrNull;
    if (d == null || isDisposed || !_selectable) return;
    if (_selection case final s?) {
      s.price = d.price;
      return;
    }
    final s = _createSelection?.call(d);
    if (s == null) return;
    _selection = s..addListener(notify);
    s.load();
  }

  /// Misafirken kurulan seçim girişten sonra üyenin kişileriyle yeniden kurulur; seçimi kişi sayfada yapar.
  void restartSelection() {
    _dropSelection();
    _syncSelection();
    notify();
  }

  void _dropSelection() {
    _selection
      ?..removeListener(notify)
      ..dispose();
    _selection = null;
  }

  @override
  set state(ViewState<EventDetail> value) {
    super.state = value;
    _syncSelection();
  }

  @override
  void dispose() {
    _dropSelection();
    super.dispose();
  }

  @override
  Object? get memoKey => eventId;

  @override
  Future<ApiResult<EventDetail>> fetch() => _repo.detail(eventId);

  @override
  Future<void> load() async {
    final known = _selection;
    await super.load();
    if (!isDisposed && known != null && known == _selection) unawaited(known.load());
    await _checkAudience();
  }

  /// Yalnız personele özel programda, oturum açık yetişkin için şartlar okunur. Sayfada seçim varsa kural seçili kişiye
  /// göre [ProgramSelectionViewModel.outsideAudience]'tadır (site `ProgramSatinAlma`), burada ayrıca sorulmaz.
  Future<void> _checkAudience() async {
    final d = state.dataOrNull;
    final pending = d == null || _selection != null || !(d.registration?.staffOnly ?? false) ? null : _audience?.call(d.id);
    final outside = pending == null ? false : (await pending).dataOrNull?.outsideAudience ?? false;
    if (isDisposed || outside == _outsideAudience) return;
    _outsideAudience = outside;
    notify();
  }

  /// Bekleme listesi CTA'sından mı başvuruluyor (başvuru ekranı bekleme kutusu işaretli açılır)?
  bool get waitlistMode => cta == EventCta.waitlist;

  /// Başvuru ekranından dönen sonucu işler; ekranda gösterilecek sonucu döner.
  EventApplyOutcome? applied(EventApplyResult data) {
    final current = state.dataOrNull;
    if (current == null || isDisposed) return null;
    final kind = switch (data.status) {
      'waitlisted' => EventApplyKind.waitlisted,
      'paymentPending' => EventApplyKind.paymentPending,
      'paymentProcessing' => EventApplyKind.paymentProcessing,
      'paymentFailed' => EventApplyKind.failed,
      _ when data.documentReview => EventApplyKind.documentReview,
      _ => EventApplyKind.applied,
    };
    if (kind == EventApplyKind.failed) return EventApplyOutcome(kind, message: data.message);
    final waitlisted = kind == EventApplyKind.waitlisted;
    // Ödemesi bekleyen kayıt da başvurulmuş sayılır (kayıt oluştu; yer süreli bloke).
    state = ViewSuccess(current.copyWith(
      applicationStatus: waitlisted ? 'waitlisted' : 'applied',
      attendeeCount: data.attendeeCount ?? (waitlisted ? current.attendeeCount : current.attendeeCount + 1),
    ));
    final payBy = kind == EventApplyKind.paymentPending ? data.payBy : null;
    return EventApplyOutcome(kind, message: data.message, payBy: payBy, paymentAfterReview: data.paymentAfterReview);
  }
}

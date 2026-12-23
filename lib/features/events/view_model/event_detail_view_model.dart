import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/services/registration_status.dart';
import '../../../data/repositories/event_repository.dart';
import '../../services/registration_refresher.dart';

/// Alt CTA'nın durumu. [notYetOpen]…[invited]: sunucunun kayıt kodu (`kayitDurumu.kod`); [closed] KAPALI ya da kod
/// gelmeyen eski yanıtta kapalı.
enum EventCta { apply, applied, waitlist, waitlisted, full, closed, quotaBlocked, notYetOpen, salesEnded, started, invited }

/// [paymentPending]: kayıt oluştu, ödeme yapılmadı (Başvurularım'dan ödenir). [paymentProcessing]: ödeme sayfası açıldı,
/// sonuç henüz kesinleşmedi. [failed]: ödeme reddedildi, kayıt iptal edildi (başvurulmamış sayılır).
enum EventApplyKind { applied, waitlisted, paymentPending, paymentProcessing, failed }

class EventApplyOutcome {
  const EventApplyOutcome(this.kind, {this.message, this.payBy});

  final EventApplyKind kind;

  /// Sunucu mesajı ("Başvurun alındı…"); ödemede bankanın / sunucunun gerekçesi.
  final String? message;

  /// [EventApplyKind.paymentPending]: son ödeme anı; bilinmiyorsa null.
  final DateTime? payBy;
}

/// G2 · Etkinlik detayı. Başvuru, başvuru bilgileri ekranında (form, onay, beyan, bekleme onayı) yapılır;
/// sonucu [applied] ile işlenir. Kota/yaş/kontenjan kontrolü sunucudadır.
class EventDetailViewModel extends LoadableViewModel<EventDetail> with RegistrationWatch<EventDetail> {
  EventDetailViewModel(this._repo, this.eventId, {DateTime Function()? clock, Future<void> Function(Duration)? delay})
    : _clock = clock ?? DateTime.now {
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
  @override
  late final RegistrationRefresher<EventDetail> registrationRefresher;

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

  /// Seans seçilerek satılan program (ör. kort kiralama; hikâye, bildirim ya da bağlantıyla bu ekrana gelmiş olabilir):
  /// başvuru düğmesi başvuru formu yerine seans ekranını açar, tarih ve saat orada seçilir.
  bool get opensSessions => state.dataOrNull?.sessionSale ?? false;

  @override
  Object? get memoKey => eventId;

  @override
  Future<ApiResult<EventDetail>> fetch() => _repo.detail(eventId);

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
    return EventApplyOutcome(kind, message: data.message, payBy: payBy);
  }
}

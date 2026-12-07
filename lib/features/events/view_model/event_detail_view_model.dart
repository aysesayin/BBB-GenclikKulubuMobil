import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/repositories/event_repository.dart';

/// Alt CTA'nın durumu.
enum EventCta { apply, applied, waitlist, waitlisted, full, closed, quotaBlocked }

/// [paymentPending]: kayıt oluştu, ödeme yapılmadı (Başvurularım'dan ödenir). [paymentProcessing]: ödeme sayfası açıldı,
/// sonuç henüz kesinleşmedi. [failed]: ödeme reddedildi, kayıt iptal edildi (başvurulmamış sayılır).
enum EventApplyKind { applied, waitlisted, paymentPending, paymentProcessing, failed }

class EventApplyOutcome {
  const EventApplyOutcome(this.kind, {this.message, this.error});

  final EventApplyKind kind;

  /// Sunucu mesajı ("Başvurun alındı…").
  final String? message;
  final AppException? error;
}

/// G2 · Etkinlik detayı. Başvuru, başvuru bilgileri ekranında (form, onay, beyan, bekleme onayı) yapılır;
/// sonucu [applied] ile işlenir. Kota/yaş/kontenjan kontrolü sunucudadır.
class EventDetailViewModel extends LoadableViewModel<EventDetail> {
  EventDetailViewModel(this._repo, this.eventId, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final EventRepository _repo;
  final String eventId;
  final DateTime Function() _clock;

  /// Başvuru ekranı açıkken çift dokunmayı önler.
  bool _applying = false;
  bool get applying => _applying;

  /// Başvuru ekranı açılıyor / kapandı.
  void setApplying({required bool value}) {
    _applying = value;
    notify();
  }

  EventCta get cta {
    final d = state.dataOrNull;
    if (d == null) return EventCta.apply;
    if (d.hasApplied) return EventCta.applied;
    if (d.isWaitlisted) return EventCta.waitlisted;
    if (d.isClosed(_clock())) return EventCta.closed;
    if (d.quota case final q? when !q.eligible) return EventCta.quotaBlocked;
    if (d.isFull) return d.waitlistOpen ? EventCta.waitlist : EventCta.full;
    return EventCta.apply;
  }

  bool get canApply => !_applying && (cta == EventCta.apply || cta == EventCta.waitlist);

  /// Başvuruda gönderilen program kimliği: yüklenen detayınki (ekran CMS bağlantısından slug ile açılmış olabilir).
  String get programId => state.dataOrNull?.id ?? eventId;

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
    return EventApplyOutcome(kind, message: data.message);
  }
}

import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../apply/view_model/application_form_view_model.dart';
import '../../registration_refresher.dart';
import '../../selection/view_model/program_discount.dart';
import '../../session_priority.dart';
import 'session_cells.dart';
import 'session_poller.dart';
import 'session_rules.dart';

export 'session_cells.dart' show CellKind;
export 'session_rules.dart';

/// H2 · Haftalık seans ızgarası: hafta gezinme, kimin için, seçim + kural uyarıları, dolu seans için bekleme
/// listesi, uygun olmayan (yaş/cinsiyet) hücreler, Kolay Mod gün gezinme. Yer tutma başvuru bilgileri ekranındadır.
class SessionViewModel extends LoadableViewModel<SessionWeek> with RegistrationWatch<SessionWeek> {
  SessionViewModel(
    this._repo, {
    required String itemId,
    CartRepository? cart,
    Future<ApiResult<String>> Function(String itemId)? resolveId,
    Clock? now,
    // TODO(varsayım): Canlı kontenjan için WebSocket paketi yok; 30 sn'de bir sessiz yenileme yapılır.
    Duration? pollInterval = const Duration(seconds: 30),
    Future<void> Function(Duration)? delay,
    SessionRange? range,
  })  : _itemId = itemId,
        _resolveId = resolveId,
        _range = range,
        _now = now ?? DateTime.now {
    _weekStart = range == null ? mondayOf(_now()) : _day(range.first);
    _focusDay = range == null ? _day(_now()) : _weekStart;
    _discount = cart == null ? null : ProgramDiscount(cart, _repo, onChanged: notify);
    registrationRefresher = RegistrationRefresher<SessionWeek>(
      fetch: fetch,
      statusOf: (w) => w.registration,
      withStatus: (w, s) => w.copyWith(registration: s),
      now: _now,
      delay: delay,
    );
    _poller = pollInterval == null ? null : SessionPoller(every: pollInterval, now: _now, onTick: () => unawaited(_silentRefresh()));
  }

  final FacilityRepository _repo;

  /// Seçilen seansın indirimi; sepet deposu verilmediyse sorulmaz.
  late final ProgramDiscount? _discount;
  final Clock _now;

  /// Programın kimliği. Sitedeki havuz adresi (`/havuzlar/{tesis}/{program}`) program kimliği yerine adını (slug)
  /// taşıyabilir: [_resolveId] verildiyse ilk yüklemede bir kez kimliğe çevrilir (kimlik olduğu gibi döner).
  String _itemId;
  final Future<ApiResult<String>> Function(String itemId)? _resolveId;
  bool _idResolved = false;

  String get itemId => _itemId;

  /// Program sayfasının gün şeridi (site `GunlukSeansSeridi`): hafta yerine bu aralık en çok [rangeWindow] günlük
  /// pencerelerle istenir; pencereler arasında [nextWeek] / [prevWeek] ile geçilir. null → Pazartesi'den
  /// başlayan hafta (seans ekranı, Kolay Mod).
  final SessionRange? _range;

  /// Seansla satılan programın gün aralığı (site `GunlukSeansSeridi`): bugünden (program ileri tarihte başlıyorsa ilk
  /// gününden) [horizon] gün ileriye, programın bitişini geçmez. Satılabilir gün
  /// kalmadıysa `last` `first`'ten öncedir ([SessionRange.isEmpty]).
  static SessionRange saleRange({required DateTime starts, DateTime? ends, required int horizon, required DateTime now}) {
    final today = _day(now);
    final first = _day(starts).isAfter(today) ? _day(starts) : today;
    var last = DateTime(first.year, first.month, first.day + horizon.clamp(0, 365));
    if (ends != null && _day(ends).isBefore(last)) last = _day(ends);
    return (first: first, last: last);
  }

  /// Gün şeridinin tek seferde gösterdiği en çok gün (takvim ucu tek istekte en çok 31 gün verir).
  static const rangeWindow = 31;

  /// Panelde satış ufku tanımsızsa: site tenis kortunda 14, diğer seanslı programlarda 7 gün ileriyi gösterir.
  static const tennisHorizon = 14, defaultHorizon = 7;

  late DateTime _weekStart;
  late DateTime _focusDay;
  bool _initialLoad = true;

  /// Günü kullanıcı kendisi değiştirdi (gün / hafta gezinme): kişi değişse de ya da yeniden yüklense de gün
  /// kendiliğinden değişmez (mobil-program-kayit §5.3).
  bool _dayPicked = false;
  String? _participantId;
  String? _selectedId;
  bool _joiningWaitlist = false;
  AppException? _actionError;
  late final SessionPoller? _poller;
  @override
  late final RegistrationRefresher<SessionWeek> registrationRefresher;

  /// Bu oturumda girilen bekleme listeleri (seans id → sıra).
  /// TODO(varsayım): Sunucu seans yanıtında `waitlistPosition` döndürene kadar yalnız yerel tutulur.
  final Map<String, int> _waitlist = {};

  static DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));
  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime get weekStart => _weekStart;
  DateTime get weekEnd => switch (_range) {
    final r? => switch (DateTime(_weekStart.year, _weekStart.month, _weekStart.day + rangeWindow - 1)) {
      final end when end.isBefore(_day(r.last)) => end,
      _ => _day(r.last),
    },
    null => _weekStart.add(const Duration(days: 6)),
  };
  bool get canGoPrev => _weekStart.isAfter(_range == null ? mondayOf(_now()) : _day(_range.first));

  /// Gün şeridinin bu pencereden sonra da günü var; hafta görünümünde hep.
  bool get canGoNext => _range == null || weekEnd.isBefore(_day(_range.last));

  /// Gün şeridinin satılabilir günü kalmadı (program bitti): seçilecek bir şey yok.
  bool get noSaleDays => _range?.isEmpty ?? false;

  /// Gün şeridinde gösterilen günler (penceredeki her gün, sunucu o gün için bir şey döndürmese de); aralık boşsa boş.
  List<DateTime> get rangeDays => [
    for (var d = _weekStart; !d.isAfter(weekEnd); d = DateTime(d.year, d.month, d.day + 1)) d,
  ];
  bool get joiningWaitlist => _joiningWaitlist;

  @override
  Future<ApiResult<SessionWeek>> fetch() async {
    if (await _ensureId() case final error?) return Failure(error);
    // Satılabilir gün kalmadı: sorulacak gün yok.
    if (noSaleDays) return Success(SessionWeek(itemId: itemId, title: ''));
    return _repo.sessions(itemId, from: _weekStart, to: weekEnd);
  }

  /// Ad (slug) kimliğe çevrilemezse hatası: program yoksa [NotFoundException], bağlantı yoksa bağlantı hatası (ekran
  /// "bulunamadı" demez). Ekran hata ve "Tekrar dene" gösterir; yeniden denemede çeviri tekrarlanır. Çevrildiyse null.
  Future<AppException?> _ensureId() async {
    final resolve = _resolveId;
    if (resolve == null || _idResolved) return null;
    switch (await resolve(_itemId)) {
      case Success(:final data) when data.isNotEmpty:
        _itemId = data;
        _idResolved = true;
        return null;
      case Success():
        return const NotFoundException();
      case Failure(:final error):
        return error;
    }
  }

  @override
  Future<void> load() async {
    await super.load();
    final week = state.dataOrNull;
    if (week == null || isDisposed) return;
    // Sunucu istenen haftayı döndürmediyse (ör. mock) ilk açılışta verinin haftasına geç.
    if (_initialLoad && _range == null && days.isEmpty && week.days.isNotEmpty) {
      _weekStart = mondayOf(week.days.first.date);
      _focusDay = _day(week.days.first.date);
    }
    _initialLoad = false;
    if (!week.participants.any((p) => p.id == _participantId)) {
      _participantId = week.participants.isEmpty ? null : week.participants.first.id;
    }
    if (selectedSlot == null) _selectedId = null;
    _openOnSelectableDay();
    _poller?.start();
    _selectionChanged();
  }

  // ---- Izgara ----
  List<SessionDay> get days {
    final end = weekEnd.add(const Duration(days: 1));
    return [
      for (final d in state.dataOrNull?.days ?? const <SessionDay>[])
        if (!_day(d.date).isBefore(_weekStart) && _day(d.date).isBefore(end)) d,
    ];
  }

  /// Satırlar: haftadaki seans başlangıçları (günün dakikası).
  List<int> get rowMinutes {
    final set = <int>{};
    final visible = days.map((d) => _day(d.date)).toSet();
    for (final s in state.dataOrNull?.slots ?? const <SessionSlot>[]) {
      if (visible.contains(_day(s.start))) set.add(s.start.hour * 60 + s.start.minute);
    }
    return set.toList()..sort();
  }

  /// Hücredeki seans ([SlotIndex]: dizin hafta verisi değişince bir kez kurulur).
  SessionSlot? slotAt(DateTime day, int minuteOfDay) => _slotIndex.at(state.dataOrNull, day, minuteOfDay);
  final _slotIndex = SlotIndex();

  /// Bir günün seansları (Kolay Mod tek gün görünümü): seçili kişinin hemen kaydolabileceği seanslar başta, sonra
  /// bekleme listesi açık olanlar, en sonda seçilemeyenler (nedeniyle); aynı öncelikte saat sırası (§5).
  List<SessionSlot> slotsOn(DateTime day) {
    final d = days.where((x) => _day(x.date) == _day(day)).firstOrNull ?? SessionDay(date: _day(day), status: DayStatus.open);
    final byTime = [for (final s in state.dataOrNull?.slots ?? const <SessionSlot>[]) if (_day(s.start) == _day(day)) s]
      ..sort((a, b) => a.start.compareTo(b.start));
    return byPriority(byTime, (s) => fitOf(s, d));
  }

  /// Seansın seçili kişiye göre durumu: uygunluk seansın kuralından (cinsiyet, yaş; kişi yoksa uygun sayılır), açık =
  /// hücre seçilebilir, bekleme = dolu ve yedek kontenjanı açık.
  SessionFit fitOf(SessionSlot slot, SessionDay day) {
    final k = kindOf(slot, day);
    return SessionFit(
      fits: ineligibilityOf(slot) == null,
      open: k == CellKind.open || k == CellKind.selected,
      waitlist: k == CellKind.full && slot.waitlistOpen,
    );
  }

  /// Kişinin seçebileceği (hemen ya da bekleme listesine) seansı olan ilk gün; yoksa null.
  DateTime? get firstSelectableDay {
    for (final d in days) {
      if (_day(d.date).isBefore(_day(_now()))) continue;
      if (slotsOn(d.date).any((s) => SessionPriority.of(fitOf(s, d)).selectable)) return _day(d.date);
    }
    return null;
  }

  /// Günün seçilebilir (hemen yer tutulabilen) seans sayısı ve durumu (gün şeridi kartı).
  DayLoad loadOn(DateTime date) {
    final d = sessionDayOn(date);
    if (d.status == DayStatus.holiday) return const DayLoad(DayLoadKind.holiday);
    var free = 0, full = 0, past = 0, other = 0;
    for (final s in slotsOn(date)) {
      switch (kindOf(s, d)) {
        case CellKind.open || CellKind.selected:
          free++;
        case CellKind.full:
          full++;
        case CellKind.past:
          past++;
        case _:
          other++;
      }
    }
    if (free > 0) return DayLoad(DayLoadKind.open, free: free);
    if (full > 0) return const DayLoad(DayLoadKind.full);
    return DayLoad(past > 0 && other == 0 ? DayLoadKind.past : DayLoadKind.closed);
  }

  /// Sunucunun gün bilgisi (tatil, bakım); döndürmediyse açık gün (seansı yoksa şeritte "Kapalı").
  SessionDay sessionDayOn(DateTime date) =>
      days.where((d) => _day(d.date) == _day(date)).firstOrNull ?? SessionDay(date: _day(date));

  /// Seçilen günden sonraki (yoksa önceki) en yakın, boş saati olan gün; aralıkta yoksa null.
  DateTime? get nearestFreeDay {
    final all = rangeDays.where((d) => d != focusDay && loadOn(d).free > 0).toList();
    return all.where((d) => d.isAfter(focusDay)).firstOrNull ?? all.lastOrNull;
  }

  /// Gün şeridinden gün seçildi: o günün saatleri gösterilir, başka günün seçili saati düşer.
  void selectDay(DateTime date) {
    final d = _day(date);
    if (d == focusDay || d.isBefore(_weekStart) || d.isAfter(weekEnd)) return;
    _dayPicked = true;
    _focusDay = d;
    _selectedId = null;
    _selectionChanged();
  }

  /// Ekran kişinin seçebileceği seansı olan ilk günle açılır (yoksa ilk gün); kullanıcı günü kendisi seçtiyse ya da bir
  /// seans seçiliyse gün değişmez.
  void _openOnSelectableDay() {
    if (_dayPicked || _selectedId != null) return;
    if (firstSelectableDay case final d?) _focusDay = d;
  }

  bool isToday(DateTime d) => _day(d) == _day(_now());

  CellKind kindOf(SessionSlot? slot, SessionDay day) =>
      cellKindOf(slot, day, now: _now(), selectedId: _selectedId, issueOf: ineligibilityOf);

  /// Seçili katılımcı (kendim → profil yaş/cinsiyetiyle) için engelleyici kural; yoksa null.
  RuleIssue? ineligibilityOf(SessionSlot slot) {
    final week = state.dataOrNull, p = participant;
    if (week == null || p == null) return null;
    return blockingIssue(week: week, participant: p, slot: slot);
  }

  /// Bekleme listesindeki sıra (bu oturumda girildiyse).
  int? waitlistPositionOf(String slotId) => _waitlist[slotId];

  // ---- Seçim ----
  List<Participant> get participants => state.dataOrNull?.participants ?? const [];

  Participant? get participant {
    for (final p in participants) {
      if (p.id == _participantId) return p;
    }
    return null;
  }

  SessionSlot? get selectedSlot {
    for (final s in state.dataOrNull?.slots ?? const <SessionSlot>[]) {
      if (s.id == _selectedId) return s;
    }
    return null;
  }

  void selectParticipant(String id) {
    if (id == _participantId) return;
    _participantId = id;
    if (selectedSlot case final s? when ineligibilityOf(s) != null) _selectedId = null;
    _openOnSelectableDay();
    _selectionChanged();
  }

  void select(SessionSlot slot, SessionDay day) {
    final k = kindOf(slot, day);
    if (k != CellKind.open && k != CellKind.selected) return;
    _selectedId = slot.id;
    _selectionChanged();
  }

  /// Seçilen seansın indirimsiz ücreti: eksen bazlı fiyat tanımı varsa o, yoksa seansınki; seçim yoksa null.
  num? get selectedPrice => switch (selectedSlot) {
    final s? => state.dataOrNull?.listPrice ?? s.price,
    null => null,
  };

  /// Seçili kişiye bu seansta uygulanacak indirim; yoksa null.
  DiscountPreview? get discount => selectedSlot == null ? null : _discount?.preview;

  void _selectionChanged() {
    notify();
    unawaited(_discount?.request(itemId, amount: selectedPrice ?? 0, who: participant));
  }

  List<RuleIssue> get issues {
    final week = state.dataOrNull, p = participant, s = selectedSlot;
    if (week == null || p == null || s == null) return const [];
    return evaluateRules(rules: week.rules, participant: viewerFor(week, p), slot: s);
  }

  /// Yüzme beyanı ve diğer zorunlu bilgiler başvuru bilgileri ekranında toplanır.
  bool get canAdd => selectedSlot != null && participant != null && !registrationBlocks && !issues.any((i) => i.blocking);

  // ---- Kayıt durumu ----
  RegistrationStatus? get registration => state.dataOrNull?.registration;

  /// Program kayda kapalı (açılmadı, bitti, davetli, `kayitEylemi: YOK`…); kod bilinmiyorsa eski davranış.
  bool get registrationBlocks =>
      registration?.action == RegistrationAction.none ||
      switch (registration?.code) {
        null || RegistrationCode.unknown || RegistrationCode.open => false,
        _ => true,
      };

  // ---- Hafta / gün gezinme ----
  Future<void> nextWeek() async {
    if (!canGoNext) return;
    // Gün şeridinde yeni pencere, seçilebilir ilk günüyle açılır.
    _dayPicked = _range == null;
    _weekStart = DateTime(_weekStart.year, _weekStart.month, _weekStart.day + (_range == null ? 7 : rangeWindow));
    _focusDay = _weekStart;
    _selectedId = null;
    await load();
  }

  Future<void> prevWeek() async {
    if (!canGoPrev) return;
    _dayPicked = _range == null;
    _weekStart = DateTime(_weekStart.year, _weekStart.month, _weekStart.day - (_range == null ? 7 : rangeWindow));
    _focusDay = weekEnd;
    _selectedId = null;
    await load();
  }

  /// Kolay Mod: tek seferde gösterilen gün (haftanın içinde kalır).
  DateTime get focusDay => _focusDay.isBefore(_weekStart) || _focusDay.isAfter(weekEnd) ? _weekStart : _focusDay;

  SessionDay get focusSessionDay =>
      days.where((d) => _day(d.date) == focusDay).firstOrNull ?? SessionDay(date: focusDay, status: DayStatus.closed);

  bool get canGoPrevDay => focusDay.isAfter(_day(_now())) && (_range == null || focusDay.isAfter(_weekStart));

  Future<void> nextDay() async {
    final n = focusDay.add(const Duration(days: 1));
    if (n.isAfter(weekEnd)) return nextWeek();
    _dayPicked = true;
    _focusDay = n;
    _selectedId = null;
    notify();
  }

  Future<void> prevDay() async {
    if (!canGoPrevDay) return;
    final n = focusDay.subtract(const Duration(days: 1));
    if (n.isBefore(_weekStart)) return prevWeek();
    _dayPicked = true;
    _focusDay = n;
    _selectedId = null;
    notify();
  }

  /// Tek seferlik eylem hatası (snackbar).
  AppException? takeError() {
    final e = _actionError;
    _actionError = null;
    return e;
  }

  /// Seçili seans ve katılımcıyla başvuru bilgileri ekranının parametreleri; seçim yoksa null.
  ApplicationFormArgs? applicationArgs() {
    final slot = selectedSlot, p = participant;
    if (!canAdd || slot == null || p == null) return null;
    return ApplicationFormArgs(programId: itemId, participantId: p.id, sessionId: slot.id, slotStart: slot.start, slotEnd: slot.end, price: selectedPrice);
  }

  /// Dolu seans için bekleme listesi başvurusu (canlı): başvuru ekranı bekleme kutusu işaretli açılır.
  ApplicationFormArgs waitlistArgs(SessionSlot slot) =>
      ApplicationFormArgs(
        programId: itemId,
        participantId: participant?.id,
        sessionId: slot.id,
        slotStart: slot.start,
        slotEnd: slot.end,
        price: state.dataOrNull?.listPrice ?? slot.price,
        waitlistMode: true,
      );

  /// POST /services/items/{id}/waitlist → sıra numarası; başarısızsa [takeError].
  Future<int?> joinWaitlist(SessionSlot slot) async {
    if (_joiningWaitlist || !slot.isFull || ineligibilityOf(slot) != null) return null;
    _joiningWaitlist = true;
    notify();
    final r = await _repo.joinWaitlist(itemId, sessionId: slot.id);
    if (isDisposed) return null;
    _joiningWaitlist = false;
    if (r case Success(:final data)) _waitlist[slot.id] = data.position;
    if (r case Failure(:final error)) _actionError = error;
    notify();
    return r.dataOrNull?.position;
  }

  // ---- Canlı kontenjan ----
  /// 30 sn'lik sessiz yenileme sürüyor ([SessionPoller]: arka planda ve üstte başka ekran varken durur).
  bool get polling => _poller?.running ?? false;

  /// Ekran en üstte mi: üstüne başvuru / sepet ekranı açılınca yoklama durur, dönünce süresi dolduysa hemen yenilenir.
  void setVisible(bool visible) => _poller?.visible = visible;

  /// Yalnız takvim istenir (program, katılımcılar, fiyat ilk yüklemede geldi; değişmez). Kontenjan değişmediyse
  /// bildirim gitmez (ızgara yeniden çizilmez); değiştiyse seçim düzeltilip tek bildirim gider. Yanıt gelene kadar
  /// hafta değiştiyse ya da ekran yeniden yükleniyorsa eski haftanın verisi yazılmaz.
  Future<void> _silentRefresh() async {
    if (state is! ViewSuccess<SessionWeek>) return;
    final week = _weekStart;
    final r = await _repo.sessionCalendar(itemId, from: _weekStart, to: weekEnd);
    final shown = state;
    if (isDisposed || r is! Success<SessionCalendar> || week != _weekStart || shown is! ViewSuccess<SessionWeek>) return;
    final next = shown.data.copyWith(days: r.data.days, slots: r.data.slots);
    if (next == shown.data && !shown.fromCache) return;
    final s = next.slots.where((x) => x.id == _selectedId).firstOrNull;
    if (s == null || s.isFull || s.status != SlotStatus.open || s.notOnSale) _selectedId = null;
    state = ViewSuccess(next);
  }

  @override
  void dispose() {
    _poller?.dispose();
    super.dispose();
  }
}

/// Gün şeridinin aralığı (ilk ve son gün dahil).
typedef SessionRange = ({DateTime first, DateTime last});

extension SessionRangeX on SessionRange {
  /// Satılabilir gün yok (program bitti ya da aralık boş).
  bool get isEmpty => last.isBefore(first);
}

enum DayLoadKind { open, full, past, holiday, closed }

/// Takvimdeki günün durumu: boş saat sayısı, dolu, saatleri geçti, tatil ya da kapalı (seans yok, bakım, satışta
/// değil).
class DayLoad {
  const DayLoad(this.kind, {this.free = 0});

  final DayLoadKind kind;
  final int free;
}

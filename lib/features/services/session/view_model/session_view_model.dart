import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../apply/view_model/application_form_view_model.dart';
import '../../registration_refresher.dart';
import 'session_rules.dart';

export 'session_rules.dart';

/// [notOnSale]: program kayda kapalı (takvim `programKayitKodu`; açılmadı, satış bitti…).
enum CellKind { open, selected, full, ineligible, cancelled, maintenance, holiday, past, empty, notOnSale }

/// H2 · Haftalık seans ızgarası: hafta gezinme, kimin için, seçim + kural uyarıları, dolu seans için bekleme
/// listesi, uygun olmayan (yaş/cinsiyet) hücreler, Kolay Mod gün gezinme. Yer tutma başvuru bilgileri ekranındadır.
class SessionViewModel extends LoadableViewModel<SessionWeek> with RegistrationWatch<SessionWeek> {
  SessionViewModel(
    this._repo, {
    required this.itemId,
    Clock? now,
    // TODO(varsayım): Canlı kontenjan için WebSocket paketi yok; 30 sn'de bir sessiz yenileme yapılır.
    Duration? pollInterval = const Duration(seconds: 30),
    Future<void> Function(Duration)? delay,
  })  : _now = now ?? DateTime.now,
        _pollInterval = pollInterval {
    _weekStart = mondayOf(_now());
    _focusDay = _day(_now());
    registrationRefresher = RegistrationRefresher<SessionWeek>(
      fetch: fetch,
      statusOf: (w) => w.registration,
      withStatus: (w, s) => w.copyWith(registration: s),
      now: _now,
      delay: delay,
    );
  }

  final FacilityRepository _repo;
  final String itemId;
  final Clock _now;
  final Duration? _pollInterval;

  late DateTime _weekStart;
  late DateTime _focusDay;
  bool _initialLoad = true;
  String? _participantId;
  String? _selectedId;
  bool _joiningWaitlist = false;
  AppException? _actionError;
  Timer? _poll;
  AppLifecycleListener? _lifecycle;
  bool _foreground = true;
  DateTime? _polledAt;
  @override
  late final RegistrationRefresher<SessionWeek> registrationRefresher;

  /// Bu oturumda girilen bekleme listeleri (seans id → sıra).
  /// TODO(varsayım): Sunucu seans yanıtında `waitlistPosition` döndürene kadar yalnız yerel tutulur.
  final Map<String, int> _waitlist = {};

  static DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));
  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime get weekStart => _weekStart;
  DateTime get weekEnd => _weekStart.add(const Duration(days: 6));
  bool get canGoPrev => _weekStart.isAfter(mondayOf(_now()));
  bool get joiningWaitlist => _joiningWaitlist;

  @override
  Future<ApiResult<SessionWeek>> fetch() => _repo.sessions(itemId, from: _weekStart, to: weekEnd);

  @override
  Future<void> load() async {
    await super.load();
    final week = state.dataOrNull;
    if (week == null || isDisposed) return;
    // Sunucu istenen haftayı döndürmediyse (ör. mock) ilk açılışta verinin haftasına geç.
    if (_initialLoad && days.isEmpty && week.days.isNotEmpty) {
      _weekStart = mondayOf(week.days.first.date);
      _focusDay = _day(week.days.first.date);
    }
    _initialLoad = false;
    if (!week.participants.any((p) => p.id == _participantId)) {
      _participantId = week.participants.isEmpty ? null : week.participants.first.id;
    }
    if (selectedSlot == null) _selectedId = null;
    _startPolling();
    notify();
  }

  // ---- Izgara ----
  List<SessionDay> get days {
    final end = _weekStart.add(const Duration(days: 7));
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

  SessionSlot? slotAt(DateTime day, int minuteOfDay) {
    for (final s in state.dataOrNull?.slots ?? const <SessionSlot>[]) {
      if (_day(s.start) == _day(day) && s.start.hour * 60 + s.start.minute == minuteOfDay) return s;
    }
    return null;
  }

  /// Bir günün seansları, saate göre sıralı (Kolay Mod tek gün görünümü).
  List<SessionSlot> slotsOn(DateTime day) =>
      [for (final s in state.dataOrNull?.slots ?? const <SessionSlot>[]) if (_day(s.start) == _day(day)) s]
        ..sort((a, b) => a.start.compareTo(b.start));

  bool isToday(DateTime d) => _day(d) == _day(_now());

  CellKind kindOf(SessionSlot? slot, SessionDay day) {
    if (day.status == DayStatus.holiday) return CellKind.holiday;
    if (slot == null) return day.status == DayStatus.maintenance ? CellKind.maintenance : CellKind.empty;
    return switch (slot.status) {
      SlotStatus.holiday => CellKind.holiday,
      SlotStatus.maintenance => CellKind.maintenance,
      SlotStatus.cancelled => CellKind.cancelled,
      _ when day.status == DayStatus.maintenance || day.status == DayStatus.closed => CellKind.maintenance,
      _ when !slot.start.isAfter(_now()) => CellKind.past,
      _ when slot.notOnSale => CellKind.notOnSale,
      _ when ineligibilityOf(slot) != null => CellKind.ineligible,
      _ when slot.isFull => CellKind.full,
      _ when slot.id == _selectedId => CellKind.selected,
      _ => CellKind.open,
    };
  }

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
    notify();
  }

  void select(SessionSlot slot, SessionDay day) {
    final k = kindOf(slot, day);
    if (k != CellKind.open && k != CellKind.selected) return;
    _selectedId = slot.id;
    notify();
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

  /// Program kayda kapalı (açılmadı, bitti, davetli…); kod bilinmiyorsa eski davranış.
  bool get registrationBlocks => switch (registration?.code) {
    null || RegistrationCode.unknown || RegistrationCode.open => false,
    _ => true,
  };



  // ---- Hafta / gün gezinme ----
  Future<void> nextWeek() async {
    _weekStart = _weekStart.add(const Duration(days: 7));
    _focusDay = _weekStart;
    _selectedId = null;
    await load();
  }

  Future<void> prevWeek() async {
    if (!canGoPrev) return;
    _weekStart = _weekStart.subtract(const Duration(days: 7));
    _focusDay = weekEnd;
    _selectedId = null;
    await load();
  }

  /// Kolay Mod: tek seferde gösterilen gün (haftanın içinde kalır).
  DateTime get focusDay => _focusDay.isBefore(_weekStart) || _focusDay.isAfter(weekEnd) ? _weekStart : _focusDay;

  SessionDay get focusSessionDay =>
      days.where((d) => _day(d.date) == focusDay).firstOrNull ?? SessionDay(date: focusDay, status: DayStatus.closed);

  bool get canGoPrevDay => focusDay.isAfter(_day(_now()));

  Future<void> nextDay() async {
    final n = focusDay.add(const Duration(days: 1));
    if (n.isAfter(weekEnd)) return nextWeek();
    _focusDay = n;
    _selectedId = null;
    notify();
  }

  Future<void> prevDay() async {
    if (!canGoPrevDay) return;
    final n = focusDay.subtract(const Duration(days: 1));
    if (n.isBefore(_weekStart)) return prevWeek();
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
    return ApplicationFormArgs(programId: itemId, participantId: p.id, sessionId: slot.id, slotStart: slot.start);
  }

  /// Dolu seans için bekleme listesi başvurusu (canlı): başvuru ekranı bekleme kutusu işaretli açılır.
  ApplicationFormArgs waitlistArgs(SessionSlot slot) =>
      ApplicationFormArgs(programId: itemId, participantId: participant?.id, sessionId: slot.id, slotStart: slot.start, waitlistMode: true);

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
  // Uygulama ön planda (resumed) değilken 30 sn'lik ağ yenilemesi boşuna pil ve veri harcar: sayaç durur; öne
  // gelince süresi dolduysa hemen bir kez yenilenir ve sayaç yeniden kurulur.
  void _startPolling() {
    final every = _pollInterval;
    if (every == null) return;
    _polledAt = _now();
    if (_lifecycle != null) return;
    final s = WidgetsBinding.instance.lifecycleState;
    _foreground = s == null || s == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    if (_foreground) _schedulePoll(every);
  }

  void _schedulePoll(Duration every) {
    _poll?.cancel();
    _poll = Timer.periodic(every, (_) {
      _polledAt = _now();
      unawaited(_silentRefresh());
    });
  }

  void _onLifecycle(AppLifecycleState s) {
    final every = _pollInterval;
    final foreground = s == AppLifecycleState.resumed;
    if (every == null || isDisposed || foreground == _foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    if (_polledAt case final t? when _now().difference(t) >= every) {
      _polledAt = _now();
      unawaited(_silentRefresh());
    }
    _schedulePoll(every);
  }

  Future<void> _silentRefresh() async {
    if (state is! ViewSuccess<SessionWeek>) return;
    final r = await fetch();
    if (isDisposed || r is! Success<SessionWeek>) return;
    state = ViewSuccess(r.data, fromCache: r.fromCache);
    final s = selectedSlot;
    if (s == null || s.isFull || s.status != SlotStatus.open) _selectedId = null;
    notify();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _poll?.cancel();
    super.dispose();
  }
}

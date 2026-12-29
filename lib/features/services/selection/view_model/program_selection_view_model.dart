import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../apply/view_model/application_assist.dart';
import '../../apply/view_model/apply_models.dart';
import '../../apply/view_model/program_fit_rule.dart';
import '../../session/view_model/session_view_model.dart';
import '../../session_priority.dart';
import 'program_discount.dart';

export '../../apply/view_model/program_fit_rule.dart';

/// Program sayfasındaki seçim (site `ProgramSatinAlma`): kimin için, ardından grup ("seans") ya da seansla satılan
/// programda gün ve saat, seçim özeti ve indirimli ücret. "Kaydol" seçimi başvuru ekranına taşır ([args]).
///
/// Kişi değiştirilebilir ama programa uymuyorsa seçimler ve düğme kilitlenir, nedeni yazılır ([lock]). Kesin karar yer
/// tutmada sunucunundur. Misafirde kişi yoktur: gruplara bakılabilir, kayıt için giriş istenir.
class ProgramSelectionViewModel extends LoadableViewModel<ProgramApplication> {
  ProgramSelectionViewModel(
    this._facility,
    CartRepository cart, {
    required this.programId,
    num price = 0,
    this.guest = false,
    this.staffOnly = false,
    this.sessions,
  }) : _price = price {
    _discount = ProgramDiscount(cart, _facility, onChanged: notify);
    sessions?.addListener(notify);
  }

  final FacilityRepository _facility;
  final String programId;

  /// Programın indirimsiz ücreti (₺); ücretsizse 0. Sayfa bellekteki eski veriyle açılıp taze yanıtla değişebilir.
  num get price => _price;
  num _price;
  set price(num value) {
    if (value == _price) return;
    _price = value;
    notify();
    if (program != null) _loadDiscount();
  }

  final bool guest;

  /// Personele özel program: kişinin hedef kitlede olup olmadığı sorulur.
  final bool staffOnly;

  /// Seansla satılan programın (kort, günlük giriş) takvimi; dönemlik programda null. Bu view model kapatır.
  final SessionViewModel? sessions;

  late final ProgramDiscount _discount;
  late final ApplicationAssist _assist = ApplicationAssist(_facility, programId);

  String? _participantId;
  String? _groupId;
  bool _showMissing = false;
  bool _allGroups = false;
  final Set<String> _outside = {};
  int _audienceSeq = 0;

  @override
  Future<ApiResult<ProgramApplication>> fetch() => _facility.programApplication(programId);

  @override
  Future<void> load() async {
    await Future.wait([super.load(), ?sessions?.load()]);
    if (isDisposed || program == null) return;
    // Kişi seçilmediyse kendisi (site `WhoPicker`).
    if (participant == null) _participantId = participants.firstOrNull?.id;
    if (group == null) _groupId = null;
    // Uygunluk ve indirim sayfayı bekletmez; geldikçe işlenir.
    unawaited(_personChanged());
  }

  // ---- Veri ----
  ProgramApplication? get program => state.dataOrNull;

  /// Seçilebilecek kişiler: hesabın sahibi ve çocukları; misafirde boş.
  List<Participant> get participants => guest ? const [] : program?.participants ?? const [];
  Participant? get participant => participants.where((x) => x.id == _participantId).firstOrNull;
  bool get hasChildren => participants.any((x) => x.relation == Relation.child);

  bool get sessionSale => sessions != null;

  /// Dönemlik programın grupları; seansla satılan programda seans takvimden seçilir.
  List<ApplicationGroup> get groups => sessionSale ? const [] : program?.groups ?? const [];
  ApplicationGroup? get group => groups.where((g) => g.id == _groupId).firstOrNull;
  SessionSlot? get slot => sessions?.selectedSlot;

  /// Seçim listesindeki sıra (mobil-program-kayit §5, site `GroupPicker`): seçili kişinin hemen kaydolabileceği gruplar
  /// başta, sonra bekleme listesi açık olanlar, en sonda uygun olmayan ya da dolu olanlar; aynı öncelikte sunucunun sırası.
  List<ApplicationGroup> get orderedGroups =>
      byPriority(groups, (g) => SessionFit.group(g, fits: groupUnavailable(g.id) == null));

  /// Liste uzunsa önce bu kadar grup çizilir; kalanı "Tümünü göster" ile açılır.
  static const groupLimit = 8;

  List<ApplicationGroup> get shownGroups {
    final all = orderedGroups;
    if (_allGroups || all.length <= groupLimit) return all;
    return [for (final (i, g) in all.indexed) if (i < groupLimit || g.id == _groupId) g];
  }

  void showAllGroups() {
    _allGroups = true;
    notify();
  }

  // ---- Uygunluk ----
  ProgramFitInfo? get fitInfo => switch (program) {
    final p? => ProgramFitInfo.of(p),
    null => null,
  };

  /// Kişinin programa uyumu: yaş ve cinsiyet kuralı yerelde; seçili kişide seansların sunucu kararı.
  PersonFit? fitOf(Participant x) {
    final info = fitInfo;
    return info == null ? null : ProgramAgeRule.of(info, ApplyPerson.of(x), server: _assist.availabilityFor(x.id));
  }

  /// Seçili kişi programa katılamıyor: kilidin nedeni; yoksa null.
  PersonFit? get lock {
    final who = participant;
    final fit = who == null ? null : fitOf(who);
    return fit == null || fit.ok ? null : fit;
  }

  /// Personele özel programda seçili kişi hedef kitlede değil: düğme yerine açıklama (ortak karar 0078).
  bool get outsideAudience => _outside.contains(_participantId);

  /// Grup seçili kişiye uygun değil: sunucunun kararı (`gruplar/uygunluk`, nedeniyle), gelmediyse grubun yaş ve cinsiyet
  /// kuralı. Uygunsa ya da kişi yoksa null.
  GroupAvailability? groupUnavailable(String groupId) {
    final who = participant;
    final g = groups.where((g) => g.id == groupId).firstOrNull;
    if (who == null || g == null) return null;
    final server = _assist.availabilityFor(who.id);
    if (server?[groupId] case final s?) return s.available ? null : s;
    final person = ApplyPerson.of(who);
    final age = ProgramAgeRule.fit(person.age, g.minAge, g.maxAge);
    final ok = age != AgeFit.tooYoung && age != AgeFit.tooOld && ProgramAgeRule.allows(g, person, null);
    return ok ? null : GroupAvailability(groupId: groupId, available: false);
  }

  /// Grup seçilebilir: program kişiye açık, grup kişiye uygun, yeri ya da yedek listesi var.
  bool canSelectGroup(ApplicationGroup g) => lock == null && groupUnavailable(g.id) == null && (!g.isFull || g.waitlistOpen);

  // ---- Seçim ----
  void selectParticipant(String id) {
    if (id == _participantId || !participants.any((x) => x.id == id)) return;
    _participantId = id;
    notify();
    _personChanged();
  }

  void selectGroup(String id) {
    final g = groups.where((g) => g.id == id).firstOrNull;
    if (id == _groupId || g == null || !canSelectGroup(g)) return;
    _groupId = id;
    notify();
  }

  /// Sayfadan eklenen çocuk: katılımcılar yeniden okunur, eklenen ([id], yoksa listede yeni görünen) seçilir ve döner.
  Future<Participant?> childAdded(String? id) async {
    final before = participants.map((x) => x.id).toSet();
    await load();
    if (isDisposed) return null;
    final added = participants.where((x) => id == null ? !before.contains(x.id) : x.id == id).firstOrNull;
    if (added != null) selectParticipant(added.id);
    return added;
  }

  Future<void> _personChanged() async {
    final who = participant;
    if (who != null) sessions?.selectParticipant(who.id);
    _fixGroup();
    notify();
    await Future.wait([if (who != null && groups.isNotEmpty) _loadGroups(who), _loadAudience(), _loadDiscount()]);
  }

  /// Kişiye uymayan grup seçimi düşer; seçilebilen tek grup kendiliğinden seçilir.
  void _fixGroup() {
    if (group case final g? when !canSelectGroup(g)) _groupId = null;
    if (groups.length == 1 && canSelectGroup(groups.single)) _groupId = groups.single.id;
  }

  Future<void> _loadGroups(Participant who) async {
    if (!await _assist.loadGroups(who) || isDisposed) return;
    _fixGroup();
    notify();
    await _loadDiscount();
  }

  Future<void> _loadAudience() async {
    final who = participant;
    if (!staffOnly || who == null) return;
    final seq = ++_audienceSeq;
    final r = await _facility.programConditions(programId, participantId: who.id, child: who.relation == Relation.child);
    if (isDisposed || seq != _audienceSeq || !(r.dataOrNull?.outsideAudience ?? false)) return;
    _outside.add(who.id);
    notify();
  }

  // ---- Ücret ----
  /// Seçimin indirimsiz ücreti (₺).
  num get fee => sessionSale ? sessions!.selectedPrice ?? price : price;

  /// Seçili kişinin indirimi; seansla satılan programda seçilen seansın ücretine göre.
  DiscountPreview? get discount => lock != null ? null : (sessionSale ? sessions!.discount : _discount.preview);

  /// Gösterilecek ücret: sunucunun indirimli fiyatı, yoksa indirimsiz ücret.
  num get finalFee => discount?.finalPrice ?? fee;

  Future<void> _loadDiscount() async {
    if (sessionSale) return;
    await _discount.request(programId, amount: price, who: lock == null ? participant : null);
  }

  // ---- Kaydol ----
  /// Kalan yer: seçili grubun, yoksa programın; bilinmiyorsa null.
  int? get spotsLeft => sessionSale ? null : (group?.left ?? program?.left);

  /// Seçilen grubun (grupsuz programda programın) yeri yok.
  bool get full => group?.isFull ?? (groups.isEmpty && (program?.left ?? 1) <= 0);
  bool get waitlistOpen => group?.waitlistOpen ?? program?.waitlistOpen ?? false;

  bool get needsChoice => sessionSale ? slot == null : groups.isNotEmpty && group == null;

  /// Düğme açık mı: seçim eksikse de açıktır, dokununca eksik yer gösterilir ([revealMissing]); seansla satılan
  /// programın satılabilir günü kalmadıysa kapalı.
  bool get canContinue =>
      program != null &&
      lock == null &&
      !outsideAudience &&
      !(sessions?.registrationBlocks ?? false) &&
      !(sessions?.noSaleDays ?? false) &&
      !(sessions?.issues.any((i) => i.blocking) ?? false);

  /// "Kaydol"a seçim yapılmadan basıldı: seçim yeri kırmızı notla işaretlenir (WCAG 3.3.1).
  bool get showMissing => _showMissing && needsChoice;

  void revealMissing() {
    _showMissing = true;
    notify();
  }

  /// Başvuru ekranına taşınan seçim; eksik ya da kilitliyse null.
  ApplicationFormArgs? args({bool waitlistMode = false}) {
    final who = participant;
    if (who == null || !canContinue || needsChoice) return null;
    if (sessions case final s?) return s.applicationArgs();
    return ApplicationFormArgs(
      programId: programId,
      source: ApplySource.event,
      participantId: who.id,
      groupId: group?.id,
      price: price,
      waitlistMode: waitlistMode || (full && waitlistOpen),
    );
  }

  @override
  void dispose() {
    sessions
      ?..removeListener(notify)
      ..dispose();
    super.dispose();
  }
}

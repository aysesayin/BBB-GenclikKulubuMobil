import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/events/event_detail.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_conditions.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/event_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../payment/registration_payment.dart';
import '../../registration_refresher.dart';
import 'application_assist.dart';

/// Başvuru ekranı nereden açıldı: seans ekranı (yer tut → sepet) ya da etkinlik detayı (yer tut + onayla).
enum ApplySource { session, event }

/// `/basvuru/:programId` rotasının `extra` parametresi.
class ApplicationFormArgs {
  const ApplicationFormArgs({
    required this.programId,
    this.source = ApplySource.session,
    this.participantId,
    this.sessionId,
    this.slotStart,
    this.waitlistMode = false,
  });

  final String programId;
  final ApplySource source;

  /// Seans ekranında seçilen katılımcı (hazır seçili gelir).
  final String? participantId;

  /// Seçilen seans (canlıda yalnız SEANS modelinde gönderilir) ve başlangıcı (grubu önceden seçmek için).
  final String? sessionId;
  final DateTime? slotStart;

  /// Kullanıcı "Bekleme listesine gir"e basarak geldi: bekleme kutusu işaretli gelir.
  final bool waitlistMode;
}

/// Ekranın verisi: program başvurusu + şu an sepetteki kalemler (tek kayıt uyarısı için).
class ApplicationFormData {
  const ApplicationFormData({required this.program, this.cartItems = const []});

  final ProgramApplication program;
  final List<CartItem> cartItems;
}

enum ApplyOutcomeKind { held, eventDone, failed }

class ApplyOutcome {
  const ApplyOutcome.held(this.hold) : kind = ApplyOutcomeKind.held, event = null, error = null;
  const ApplyOutcome.eventDone(this.event) : kind = ApplyOutcomeKind.eventDone, hold = null, error = null;
  const ApplyOutcome.failed(this.error) : kind = ApplyOutcomeKind.failed, hold = null, event = null;

  final ApplyOutcomeKind kind;
  final CartHold? hold;
  final EventApplyResult? event;
  final AppException? error;
}

/// Eksik bırakılan zorunlu bilgiler (gönder düğmesinin üstünde listelenir).
class ApplyMissing {
  const ApplyMissing({
    this.group = false,
    this.fields = const [],
    this.consents = const [],
    this.declarations = const [],
    this.swim = false,
    this.waitlist = false,
    this.documents = const [],
  });

  final bool group, swim, waitlist;

  /// Boş zorunlu alanların etiketleri, işaretlenmemiş zorunlu onayların, beyan bekleyen zorunlu şartların ve
  /// yüklenmemiş zorunlu istenen belgelerin adları.
  final List<String> fields, consents, declarations, documents;

  bool get isEmpty =>
      !group && !swim && !waitlist && fields.isEmpty && consents.isEmpty && declarations.isEmpty && documents.isEmpty;
}

/// Başvuru bilgileri: kimin için, grup, form, onaylar, katılım şartları (beyanlar, belge, veli kaydı), bekleme
/// listesi onayı ve ön denetim. Şartlar katılımcıya göre sunucudan gelir; alınamazsa sabit beyan kutuları kalır.
/// Gönderimde seans akışında sepete yer tutulur, etkinlikte yer tutulup hemen onaylanır; ücretli etkinlikte ödeme
/// hemen başlatılır (`applications` + `payment`). Hata olursa doldurulanlar korunur.
class ApplicationFormViewModel extends LoadableViewModel<ApplicationFormData> {
  ApplicationFormViewModel(
    this._facility,
    this._cart,
    this._events, {
    required ApplicationRepository applications,
    required PaymentLauncher payment,
    required this.args,
    DateTime Function()? now,
  }) : _applications = applications,
       _payment = payment,
       _now = now ?? DateTime.now;

  final FacilityRepository _facility;
  final CartRepository _cart;
  final EventRepository _events;
  final ApplicationRepository _applications;
  final PaymentLauncher _payment;
  final ApplicationFormArgs args;
  final DateTime Function() _now;

  /// Veli izni bu yaşın altında istenir (sunucu kuralı katılımcının yaşına bakar).
  static const adultAge = 18;

  /// Etkinlikte her denemenin anahtarı yeni: deneme yeniden yer tutar, mükerrer kaydı tutmadaki program denetimi
  /// önler. Sabit anahtar yarıda kesilen onayın `işleniyor` kaydına takılırdı (site de her yer tutmada yeniler).
  String _newKey() => 'apply-${args.programId}-${_now().microsecondsSinceEpoch}-${++_attempts}';
  int _attempts = 0;

  String? _participantId;
  String? _groupId;
  final Map<String, String> _answers = {};
  final Set<String> _consents = {};
  bool _health = false;
  bool _parentConsent = false;
  bool _swim = false;
  late bool _waitlistConsent = args.waitlistMode;
  bool _initialized = false;

  ProgramConditions? _conditions;
  bool _conditionsLoading = false;
  int _conditionsSeq = 0;

  /// Şartlardaki işaretli beyan kodları; katılımcı değişince sıfırlanır (beyan kişiye özgü).
  final Set<String> _declared = {};

  /// İstenen belgeler (proje kararı 0013): programın belge şartları, katılımcıya göre (önceki uygun karar kişiye
  /// bağlı). Yüklenenler şart kimliğine göre tutulur; belge kişiye bağlı olduğundan katılımcı değişince silinir.
  List<RequiredDocument> _requiredDocs = const [];
  bool _requiredDocsLoading = false;
  int _requiredDocsSeq = 0;
  final Map<String, ({String id, String name})> _uploadedDocs = {};
  final Set<String> _uploadingDocs = {};
  final Set<String> _failedDocs = {};

  Precheck? _precheck;
  int _precheckSeq = 0;
  bool _submitting = false;
  AppException? _submitError;

  late final ApplicationAssist _assist = ApplicationAssist(_facility, args.programId);
  int _prefillVersion = 0;

  /// Sunucu kaydı kapalı dedi (422 `program.kayit_kapali` / `program.davetli`): gönderim kapanır.
  RegistrationCode? _closedCode;

  @override
  Future<ApiResult<ApplicationFormData>> fetch() async {
    final results = await Future.wait<Object>([_facility.programApplication(args.programId), _cart.cart()]);
    final program = results[0] as ApiResult<ProgramApplication>;
    final cart = (results[1] as ApiResult<CartSnapshot>).dataOrNull?.cart.items ?? const <CartItem>[];
    return program.map((p) => ApplicationFormData(program: p, cartItems: cart));
  }

  @override
  Future<void> load() async {
    await super.load();
    final p = program;
    if (p == null || isDisposed) return;
    if (!_initialized) {
      _initialized = true;
      _participantId = p.participants.any((x) => x.id == args.participantId) ? args.participantId : p.participants.firstOrNull?.id;
      _groupId = _initialGroup(p)?.id;
    }
    notify();
    await Future.wait([_runPrecheck(), _loadConditions(), _loadAssist(), _loadRequiredDocuments()]);
  }

  ApplicationGroup? _initialGroup(ProgramApplication p) {
    if (p.groups.length == 1) return p.groups.single;
    final start = args.slotStart;
    if (start == null) return null;
    return p.groups.where((g) => g.matches(start)).firstOrNull;
  }

  // ---- Veri ----
  ProgramApplication? get program => state.dataOrNull?.program;
  List<Participant> get participants => program?.participants ?? const [];
  List<ApplicationGroup> get groups => program?.groups ?? const [];
  List<ApplicationField> get fields => program?.fields ?? const [];
  List<ApplicationConsent> get consentItems => program?.consents ?? const [];

  /// Gönderimde bırakılacak sepet kalemleri.
  List<CartItem> get replacedCartItems => state.dataOrNull?.cartItems ?? const [];

  Participant? get participant => participants.where((p) => p.id == _participantId).firstOrNull;
  ApplicationGroup? get group => program?.group(_groupId);
  String answer(String key) => _answers[key] ?? '';
  bool consentChecked(String id) => _consents.contains(id);
  bool get health => _health;
  bool get parentConsent => _parentConsent;
  bool get swimConfirmed => _swim;
  bool get waitlistConsent => _waitlistConsent;
  Precheck? get precheck => _precheck;
  bool get submitting => _submitting;
  AppException? get submitError => _submitError;

  bool get needsGroup => groups.isNotEmpty;

  /// Grup seçili katılımcıya uygun değilse sunucunun nedeni (ör. yaş); bilinmiyorsa null.
  GroupAvailability? groupUnavailable(String groupId) => _assist.unavailable(groupId);

  /// Ön doldurma yeni değer yazınca artar: metin alanları yeniden kurulur (anahtarın parçası).
  int get prefillVersion => _prefillVersion;

  /// En az bir alan hâlâ hesap bilgisinden gelen öneriyi taşıyor ("hesap bilgilerinle dolduruldu" notu).
  bool get showsPrefillNote => fields.any((f) => _assist.isSuggested(f.key, answer(f.key)));
  RegistrationCode? get closedCode => _closedCode;

  /// Katılımcıya uygulanan şartlar; null = yükleniyor ya da alınamadı.
  ProgramConditions? get conditions => _conditions;
  bool get conditionsLoading => _conditionsLoading;

  /// Şartlar alınamadı (eski sunucu, ağ hatası): sabit sağlık / veli izni / yüzme kutuları gösterilir.
  bool get legacyDeclarations => _conditions == null && !_conditionsLoading;
  bool declared(String code) => _declared.contains(code);
  bool conditionMet(ConditionItem item) => item.satisfied(_declared, child: _forChild);
  bool get _forChild => participant?.relation == Relation.child;

  /// Belgelerim'de belge sahibi: çocuk adına başvuruda çocuk, kendisi için boş.
  String? get documentOwnerId => switch (participant) {
    final who? when who.relation == Relation.child => who.id,
    _ => null,
  };

  /// Programın istediği belgeler (yoksa boş); önceki uygun kararla karşılananlarda yükleme alanı yok.
  List<RequiredDocument> get requiredDocuments => _requiredDocs;
  ({String id, String name})? uploadedDocument(String requirementId) => _uploadedDocs[requirementId];
  bool documentUploading(String requirementId) => _uploadingDocs.contains(requirementId);
  bool documentFailed(String requirementId) => _failedDocs.contains(requirementId);

  bool get requiresSwim => legacyDeclarations && (program?.requiresSwimConfirmation ?? false);
  bool get showParentConsent => legacyDeclarations && (participant?.age ?? adultAge) < adultAge;

  /// Seçili grubun (grupsuz programda programın) kontenjanı dolu mu? Grup seçilmeden karar verilmez.
  bool get isFull {
    if (needsGroup) return group?.isFull ?? false;
    final left = program?.left;
    return left != null && left <= 0;
  }

  bool get waitlistOpen => needsGroup ? (group?.waitlistOpen ?? false) : (program?.waitlistOpen ?? false);

  /// Gönderim bekleme listesine yazılmakla sonuçlanacak mı?
  bool get willWaitlist => isFull && waitlistOpen && _waitlistConsent;

  ApplyMissing get missing => ApplyMissing(
    group: needsGroup && group == null,
    fields: [for (final f in fields) if (f.required && answer(f.key).trim().isEmpty) f.label],
    consents: [for (final c in consentItems) if (c.required && !_consents.contains(c.id)) c.title],
    // Belge ve yaş gibi beyansız eksikler ön denetim nedenlerinde görünür.
    declarations: [
      for (final i in _conditions?.items ?? const <ConditionItem>[])
        if (i.required && i.declarations.isNotEmpty && !conditionMet(i)) i.title,
    ],
    swim: requiresSwim && !_swim,
    waitlist: isFull && waitlistOpen && !_waitlistConsent,
    documents: [
      for (final d in _requiredDocs)
        if (d.required && d.needsUpload && !_uploadedDocs.containsKey(d.id)) d.name,
    ],
  );

  bool get blocked =>
      _closedCode != null ||
      _precheck?.block != null ||
      (isFull && !waitlistOpen) ||
      (group != null && _assist.unavailable(group!.id) != null);

  bool get canSubmit =>
      !_submitting &&
      !_conditionsLoading &&
      !_requiredDocsLoading &&
      _uploadingDocs.isEmpty &&
      participant != null &&
      !blocked &&
      missing.isEmpty;

  // ---- Seçimler ----
  void selectParticipant(String id) {
    if (id == _participantId || !participants.any((p) => p.id == id)) return;
    _participantId = id;
    _submitError = null;
    _conditions = null;
    _declared.clear();
    _requiredDocs = const [];
    _uploadedDocs.clear();
    _uploadingDocs.clear();
    _failedDocs.clear();
    notify();
    _runPrecheck();
    _loadConditions();
    _loadAssist();
    _loadRequiredDocuments();
  }

  void selectGroup(String id) {
    if (id == _groupId || !groups.any((g) => g.id == id) || _assist.unavailable(id) != null) return;
    _groupId = id;
    _submitError = null;
    notify();
    _runPrecheck();
  }

  void setAnswer(String key, String value) {
    final f = fields.where((f) => f.key == key).firstOrNull;
    if (f == null) return;
    _answers[key] = value.length > f.maxLength ? value.substring(0, f.maxLength) : value;
    notify();
  }

  void setConsent(String id, {required bool value}) {
    value ? _consents.add(id) : _consents.remove(id);
    notify();
  }

  void setHealth({required bool value}) => _set(() => _health = value);
  void setParentConsent({required bool value}) => _set(() => _parentConsent = value);
  void setSwimConfirmed({required bool value}) => _set(() => _swim = value);
  void setWaitlistConsent({required bool value}) => _set(() => _waitlistConsent = value);

  void setDeclaration(String code, {required bool value}) {
    if (!(_conditions?.declarationCodes.contains(code) ?? false)) return;
    value ? _declared.add(code) : _declared.remove(code);
    notify();
  }

  /// Belgelerim'den dönünce: belge durumu ve engel yeniden okunur, işaretli beyanlar korunur.
  Future<void> recheck() => Future.wait([_runPrecheck(), _loadConditions()]);

  void _set(void Function() change) {
    change();
    notify();
  }

  // ---- Ön denetim ----
  Future<void> _runPrecheck() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    final seq = ++_precheckSeq;
    final r = await _cart.precheck(
      programId: p.programId,
      participantId: who.id,
      groupId: _groupId,
      sessionId: p.sessionSale ? args.sessionId : null,
    );
    if (isDisposed || seq != _precheckSeq) return;
    _precheck = r.dataOrNull;
    notify();
  }

  // ---- Katılım şartları ----
  Future<void> _loadConditions() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    final seq = ++_conditionsSeq;
    _conditionsLoading = true;
    final r = await _facility.programConditions(p.programId, participantId: who.id, child: who.relation == Relation.child);
    if (isDisposed || seq != _conditionsSeq) return;
    _conditions = r.dataOrNull;
    _conditionsLoading = false;
    notify();
  }

  // ---- İstenen belgeler ----
  /// Alınamazsa liste boş kalır: zorunlu belge eksikse sunucu yer tutmada `kayit.belge_eksik` ile söyler.
  Future<void> _loadRequiredDocuments() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    final seq = ++_requiredDocsSeq;
    _requiredDocsLoading = true;
    final r = await _cart.requiredDocuments(p.programId, childId: documentOwnerId);
    if (isDisposed || seq != _requiredDocsSeq) return;
    _requiredDocs = r.dataOrNull ?? const [];
    _requiredDocsLoading = false;
    notify();
  }

  /// Seçilen dosya hemen kayıt belgesi olarak yüklenir (çocuk adına başvuruda çocuğun); kimliği yer tutmada gider.
  /// Yükleme sürerken katılımcı değişirse sonuç bırakılır.
  Future<bool> uploadDocument(RequiredDocument doc, {required String path, required String name}) async {
    if (_uploadingDocs.contains(doc.id) || !_requiredDocs.any((d) => d.id == doc.id)) return false;
    final who = _participantId;
    _uploadingDocs.add(doc.id);
    _failedDocs.remove(doc.id);
    _submitError = null;
    notify();
    final r = await _cart.uploadRegistrationDocument(path: path, name: name, childId: documentOwnerId);
    if (isDisposed || who != _participantId) return false;
    _uploadingDocs.remove(doc.id);
    switch (r) {
      case Success(:final data):
        _uploadedDocs[doc.id] = (id: data, name: name);
      case Failure():
        _uploadedDocs.remove(doc.id);
        _failedDocs.add(doc.id);
    }
    notify();
    return r is Success;
  }

  // ---- Uygunluk ve ön doldurma ----
  Future<void> _loadAssist() async {
    final who = participant;
    if (who == null) return;
    if (!await _assist.load(who, _answers, fields.map((f) => f.key)) || isDisposed) return;
    // Seçili grup bu kişiye uygun değilse (birden çok grup varken) seçim kalkar.
    if (_groupId case final id? when groups.length > 1 && _assist.unavailable(id) != null) _groupId = null;
    _prefillVersion++;
    notify();
  }

  // ---- Gönderim ----
  ApplicationSubmission get submission => ApplicationSubmission(
    programId: args.programId,
    participantId: _participantId ?? '',
    sessionId: args.sessionId,
    sessionSale: program?.sessionSale ?? false,
    groupId: needsGroup ? _groupId : null,
    answers: {
      for (final f in fields)
        if (answer(f.key).trim().isNotEmpty) f.key: answer(f.key).trim(),
    },
    consents: {
      for (final c in consentItems)
        if (_consents.contains(c.id)) c.id: c.hash,
    },
    health: legacyDeclarations && _health,
    parentConsent: showParentConsent && _parentConsent,
    swimConfirmed: requiresSwim && _swim,
    declarations: _submittedDeclarations,
    waitlistConsent: willWaitlist,
    // Yalnız listede olan ve önceki kararla karşılanmayan şartların yüklemeleri (site `istenenBelgeGovdesi`).
    documents: {
      for (final d in _requiredDocs)
        if (d.needsUpload)
          if (_uploadedDocs[d.id] case final u?) d.id: u.id,
    },
  );

  /// İşaretli kutulardan yalnız sunucunun hâlâ eksik dediği şartlarınki gider: belge yüklenip şart sağlanınca kutular
  /// gizlenir (`condition_parts`), işaretli kalmış beyan (ör. "eşlik edeceğim") görünmeden kayda yazılmamalı.
  Set<String> get _submittedDeclarations => {
    for (final i in _conditions?.items ?? const <ConditionItem>[])
      if (i.status != ConditionStatus.met)
        for (final d in i.declarations)
          if (_declared.contains(d.code)) d.code,
  };

  /// Sunucunun uygunluk hatası (yer tutmada 422): engelleyen kriter, çoğunlukla eksik belge (Belgelerim'den yüklenir).
  static const ineligibleCode = 'sepet.uygunsuz';

  Future<ApplyOutcome> submit() async {
    if (!canSubmit) return const ApplyOutcome.failed(null);
    _submitting = true;
    _submitError = null;
    notify();
    final s = submission;
    final outcome = switch (args.source) {
      ApplySource.session => switch (await _cart.hold(s)) {
        Success(:final data) => ApplyOutcome.held(data),
        Failure(:final error) => ApplyOutcome.failed(error),
      },
      ApplySource.event => switch (await _events.apply(s, idempotencyKey: _newKey())) {
        Success(:final data) => ApplyOutcome.eventDone(await _payIfNeeded(data)),
        Failure(:final error) => ApplyOutcome.failed(error),
      },
    };
    if (isDisposed) return outcome;
    _submitting = false;
    _submitError = outcome.error;
    _closedCode = registrationCodeOf(outcome.error) ?? _closedCode;
    notify();
    // Sunucu yeni bir engel bildirdiyse (ör. mükerrer kayıt) engel kutusunda görünsün; belge hatasında
    // (`kayit.belge_eksik`, `kayit.belge_gecersiz`) istenen belgeler yeniden okunur, yüklenenler korunur.
    if (outcome.kind == ApplyOutcomeKind.failed) {
      await Future.wait([
        _runPrecheck(),
        if (outcome.error?.code?.startsWith('kayit.belge_') ?? false) _loadRequiredDocuments(),
      ]);
    }
    return outcome;
  }

  /// Ücretli etkinlik: kayıt oluştu ama yer süreli bloke edildi (`paymentPending`) → ödeme hemen başlatılır.
  /// Başarılıysa sonuç `applied`; sonuç gelmediyse `paymentProcessing`; banka reddettiyse `paymentFailed` (kayıt
  /// iptal, yer bırakıldı); ödeme yapılamadıysa `paymentPending` kalır (gerekçe [EventApplyResult.message]) ve
  /// kullanıcı Başvurularım'dan öder. Veli eşliğinde velinin kendi kaydı da ödeme bekleyebilir: kayıtlar sırayla
  /// ödenir; biri ödenmezse sonuç `paymentPending` kalır (süre dolunca sunucu ikisini birlikte iptal eder).
  Future<EventApplyResult> _payIfNeeded(EventApplyResult r) async {
    final id = r.registrationId;
    if (r.status != 'paymentPending' || id == null) return r;
    final ids = [id, ...r.moreRegistrationIds];
    for (var i = 0; i < ids.length; i++) {
      final attempt = await payRegistration(_applications, _payment, ids[i], title: program?.title, step: i + 1, steps: ids.length);
      if (attempt.kind == PaymentOutcome.success) continue;
      return switch (attempt.kind) {
        PaymentOutcome.pending when i == ids.length - 1 => r.copyWith(status: 'paymentProcessing', message: null),
        PaymentOutcome.failed when attempt.closed => r.copyWith(status: 'paymentFailed', message: attempt.message),
        PaymentOutcome.failed => r.copyWith(message: attempt.message),
        // Ödemeden çıkıldı ya da sonucu beklenen ödemeden sonra ödenecek kayıt kaldı: yer süre dolana kadar
        // ayrılı; Başvurularım'dan ödenir.
        _ => r,
      };
    }
    // Ayırma bilgisi ("yer 15 dk ayrıldı") ödeme tamamlanınca anlamını yitirir.
    return r.copyWith(status: 'applied', message: null);
  }
}

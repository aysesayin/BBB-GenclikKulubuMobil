import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_conditions.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/event_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../registration_refresher.dart';
import 'application_assist.dart';
import 'apply_documents.dart';
import 'apply_eligibility.dart';
import 'apply_event_payment.dart';
import 'apply_models.dart';
import 'apply_rules.dart';
import 'apply_summary.dart';

export 'apply_models.dart';
export 'apply_rules.dart';

/// Başvuru bilgileri: hizmet özeti ve onayı, form, onaylar, katılım şartları (beyanlar, belge, veli kaydı), bekleme
/// listesi onayı ve ön denetim. Kişi ve seans program sayfasında seçilir ([args]), burada yeniden sorulmaz. Şartlar
/// katılımcıya göre sunucudan gelir; alınamazsa sabit beyan kutuları kalır.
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
  bool _confirmed = false;
  late bool _waitlistConsent = args.waitlistMode;
  bool _initialized = false;

  /// Ön denetim, katılım şartları ve işaretli beyanlar.
  late final ApplyEligibility _check = ApplyEligibility(_cart, _facility);

  /// İstenen belgeler (proje kararı 0013).
  late final ApplyDocuments _docs = ApplyDocuments(_cart);

  bool _submitting = false;
  AppException? _submitError;

  late final ApplicationAssist _assist = ApplicationAssist(_facility, args.programId);
  int _prefillVersion = 0;

  /// Sunucu kaydı kapalı dedi (422 `program.kayit_kapali` / `program.davetli`): gönderim kapanır.
  RegistrationCode? _closedCode;

  /// Kayıt özetinin indirim satırları (`indirim/onizleme`, site `basvuru` sayfası); son istenen tutarlar.
  List<DiscountLine> _discountLines = const [];
  (num, num)? _previewFor;
  int _previewSeq = 0;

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
      // Seçilen kişi listede yoksa (ör. profil okunamadı) başkasına düşülmez: kayıt yanlış kişiye açılmasın.
      _participantId = args.participantId ?? p.participants.firstOrNull?.id;
      _groupId = _initialGroup(p)?.id;
    }
    notify();
    await Future.wait([_runPrecheck(), _loadConditions(), _loadSuggestions(), _loadRequiredDocuments()]);
  }

  ApplicationGroup? _initialGroup(ProgramApplication p) {
    if (p.groups.length == 1) return p.groups.single;
    if (p.group(args.groupId) case final g?) return g;
    final start = args.slotStart;
    if (start == null) return null;
    return p.groups.where((g) => g.matches(start)).firstOrNull;
  }

  // ---- Veri ----
  ProgramApplication? get program => state.dataOrNull?.program;
  List<Participant> get participants => program?.participants ?? const [];
  List<ApplicationGroup> get groups => program?.groups ?? const [];

  /// Kişi ya da seans seçilmeden gelindi (ör. seçilen grup artık yok): form yerine "Önce bir program seç".
  bool get selectionMissing => program != null && (participant == null || (needsGroup && group == null));
  List<ApplicationField> get fields => program?.fields ?? const [];
  List<ApplicationConsent> get consentItems => program?.consents ?? const [];

  /// Gönderimde bırakılacak sepet kalemleri.
  List<CartItem> get replacedCartItems => state.dataOrNull?.cartItems ?? const [];

  String? get participantId => _participantId;
  String? get groupId => _groupId;
  Participant? get participant => participants.where((p) => p.id == _participantId).firstOrNull;
  ApplicationGroup? get group => program?.group(_groupId);
  String answer(String key) => _answers[key] ?? '';
  bool consentChecked(String id) => _consents.contains(id);
  bool get health => _health;
  bool get parentConsent => _parentConsent;
  bool get swimConfirmed => _swim;

  /// Hizmet özetindeki "Tesis, tarih ve saatleri kontrol ettim" kutusu; işaretlenmeden gönderilemez.
  bool get confirmed => _confirmed;
  bool get waitlistConsent => _waitlistConsent;
  Precheck? get precheck => _check.precheck;
  bool get submitting => _submitting;
  AppException? get submitError => _submitError;

  /// Kişi "Göster"e ya da kapalı düğmeye dokundu: kalan eksikler kırmızı çerçeve ve notla işaretlenir (WCAG 3.3.1).
  bool get showMissing => _showMissing;
  bool _showMissing = false;

  void revealMissing() {
    if (_showMissing) return;
    _showMissing = true;
    notify();
  }

  /// Ön doldurma yeni değer yazınca artar: metin alanları yeniden kurulur (anahtarın parçası).
  int get prefillVersion => _prefillVersion;

  /// En az bir alan hâlâ hesap bilgisinden gelen öneriyi taşıyor ("hesap bilgilerinle dolduruldu" notu).
  bool get showsPrefillNote => fields.any((f) => _assist.isSuggested(f.key, answer(f.key)));
  RegistrationCode? get closedCode => _closedCode;

  /// Katılımcıya uygulanan şartlar; null = yükleniyor ya da alınamadı.
  ProgramConditions? get conditions => _check.conditions;
  bool get conditionsLoading => _check.conditionsLoading;

  bool declared(String code) => _check.declared(code);
  bool conditionMet(ConditionItem item) => _check.met(item, child: participant?.relation == Relation.child);

  /// Programın istediği belgeler (yoksa boş); önceki uygun kararla karşılananlarda yükleme alanı yok.
  List<RequiredDocument> get requiredDocuments => _docs.items;
  ({String id, String name})? uploadedDocument(String requirementId) => _docs.uploaded(requirementId);
  bool documentUploading(String requirementId) => _docs.uploading(requirementId);
  bool documentFailed(String requirementId) => _docs.failed(requirementId);

  /// Belge listesi yükleniyor ya da dosya gönderiliyor; yüklenmemiş zorunlu belgeler; yer tutmada giden yüklemeler.
  bool get documentsBusy => _docs.busy;
  List<String> get missingDocuments => _docs.missingNames;
  Map<String, String> get documentUploads => _docs.submitted;

  // ---- Doldurulanlar ----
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

  void setConfirmed({required bool value}) => _set(() => _confirmed = value);
  void setHealth({required bool value}) => _set(() => _health = value);
  void setParentConsent({required bool value}) => _set(() => _parentConsent = value);
  void setSwimConfirmed({required bool value}) => _set(() => _swim = value);
  void setWaitlistConsent({required bool value}) => _set(() => _waitlistConsent = value);

  void setDeclaration(String code, {required bool value}) {
    if (_check.declare(code, value: value)) notify();
  }

  /// Belgelerim'den dönünce: belge durumu ve engel yeniden okunur, işaretli beyanlar korunur.
  Future<void> recheck() => Future.wait([_runPrecheck(), _loadConditions()]);

  void _set(void Function() change) {
    change();
    notify();
  }

  // ---- Ön denetim ve katılım şartları ----
  Future<void> _runPrecheck() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    final sessionId = p.sessionSale ? args.sessionId : null;
    if (await _check.runPrecheck(p.programId, who.id, groupId: _groupId, sessionId: sessionId) && !isDisposed) notify();
  }

  Future<void> _loadConditions() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    if (await _check.loadConditions(p.programId, who) && !isDisposed) notify();
    // Ücret muafiyeti ve veli kaydı ücreti şartlardan gelir: indirimsiz tutar ancak şimdi belli.
    if (!isDisposed) await _loadDiscountPreview();
  }

  // ---- Kayıt özeti: indirim önizlemesi ----
  /// Kayıt özetinde gösterilecek indirimler (personel indirimi dahil); boşsa özet çizilmez (ortak karar 0048).
  List<DiscountLine> get discountLines => _discountLines;

  /// Seçilen hizmetin indirimsiz ücreti (₺): seçimle gelen fiyat, yoksa programın ücreti; ücretsizse 0.
  num get serviceFee => args.price ?? ((program?.paid ?? false) ? program!.fee : 0);

  /// Kişi niteliğiyle ücretsiz katılıyor (şartların `ucretMuafiyeti`).
  bool get feeExempt => conditions?.feeExemption != null;

  /// Kayıt özetindeki kişinin kendi ücreti. Seansla satılan programın özeti satın alma ekranındadır; burada 0.
  num get _mainFee {
    final p = program;
    if (p == null || !p.paid || p.sessionSale || args.source != ApplySource.event || feeExempt) return 0;
    return p.fee;
  }

  num get _parentFee {
    final p = program;
    if (p == null || !p.paid || p.sessionSale || args.source != ApplySource.event) return 0;
    return conditions?.parentFee ?? 0;
  }

  /// İndirimsiz toplam (₺): dönem ücreti ve ücretliyse veli kaydı (site `basvuru` `fiyatKurus`).
  num get summaryFee => _mainFee + _parentFee;

  /// İndirimlerden sonraki tahmini toplam; kesin tutar ödeme başlatılırken sunucudan gelir.
  num get summaryTotal => math.max(0, summaryFee - _discountLines.fold<num>(0, (t, l) => t + l.amount));

  /// Tutar değiştiyse önizleme yeniden istenir. Eşlik eden velinin kaydı ayrı kayıttır: çocuğun hakkı (kardeş indirimi)
  /// ona uygulanmaz, kendi adına sorulur (site `indirimIstekleri`). Alınamazsa satır çizilmez, kayıt engellenmez.
  Future<void> _loadDiscountPreview() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    final key = (_mainFee, _parentFee);
    if (key == _previewFor) return;
    _previewFor = key;
    final seq = ++_previewSeq;
    if (_discountLines.isNotEmpty) {
      _discountLines = const [];
      notify();
    }
    final results = await Future.wait([
      if (key.$1 > 0) _cart.discountPreview(programId: p.programId, amount: key.$1, childId: documentOwnerId),
      if (key.$2 > 0) _cart.discountPreview(programId: p.programId, amount: key.$2),
    ]);
    if (isDisposed || seq != _previewSeq) return;
    _discountLines = DiscountPreview.mergeLines([for (final r in results) ?r.dataOrNull]);
    if (_discountLines.isNotEmpty) notify();
  }

  // ---- İstenen belgeler ----
  Future<void> _loadRequiredDocuments() async {
    final p = program, who = participant;
    if (p == null || who == null) return;
    if (await _docs.load(p.programId, childId: documentOwnerId) && !isDisposed) notify();
  }

  /// Seçilen dosya hemen kayıt belgesi olarak yüklenir.
  Future<bool> uploadDocument(RequiredDocument doc, {required String path, required String name}) async {
    if (!_docs.begin(doc.id)) return false;
    _submitError = null;
    notify();
    final r = await _docs.upload(path: path, name: name, childId: documentOwnerId);
    if (isDisposed) return false;
    _docs.finish(doc.id, name, r);
    notify();
    return r is Success;
  }

  // ---- Ön doldurma ----
  Future<void> _loadSuggestions() async {
    final who = participant;
    if (who == null) return;
    await _assist.loadSuggestions(who, _answers, fields.map((f) => f.key));
    if (isDisposed) return;
    _prefillVersion++;
    notify();
  }

  // ---- Gönderim ----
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
        Success(:final data) => ApplyOutcome.eventDone(
          await payEventIfNeeded(
            _applications,
            _payment,
            data,
            title: program?.title,
            programId: s.programId,
            summaryOf: paymentSummary,
          ),
        ),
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
}

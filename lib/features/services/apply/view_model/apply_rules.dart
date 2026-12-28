import '../../../../data/models/services/application_details.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_conditions.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/session.dart';
import '../../widgets/staff_only_parts.dart';
import 'application_form_view_model.dart';

/// Formda doldurulması gereken yerlerin kimlikleri: "Göster" ilk eksiğe kaydırır ([ApplyRules.missingTargets]).
abstract final class ApplyTargetId {
  static const summary = 'summary', swim = 'swim', waitlist = 'waitlist';
  static String field(String key) => 'field:$key';
  static String consent(String id) => 'consent:$id';
  static String condition(String id) => 'cond:$id';
  static String document(String id) => 'doc:$id';
}

/// Başvuru formunun kuralları: grup ve beyan biçimi, belge sahibi, bekleme listesi, eksikler, engel,
/// gönderilebilirlik ve gönderim gövdesi. Yalnız [ApplicationFormViewModel]'in açık durumunu okur, değiştirmez.
extension ApplyRules on ApplicationFormViewModel {
  bool get needsGroup => groups.isNotEmpty;

  /// Şartlar alınamadı (eski sunucu, ağ hatası): sabit sağlık / veli izni / yüzme kutuları gösterilir.
  bool get legacyDeclarations => conditions == null && !conditionsLoading;

  /// Belgelerim'de belge sahibi: çocuk adına başvuruda çocuk, kendisi için boş.
  String? get documentOwnerId => switch (participant) {
    final who? when who.relation == Relation.child => who.id,
    _ => null,
  };

  bool get requiresSwim => legacyDeclarations && (program?.requiresSwimConfirmation ?? false);

  /// Yaşı bilinmeyen çocukta da veli izni istenir.
  bool get showParentConsent {
    final who = participant;
    if (!legacyDeclarations || who == null) return false;
    final age = who.age;
    return age == null ? who.relation == Relation.child : age < ApplicationFormViewModel.adultAge;
  }


  /// Seçili grubun (grupsuz programda programın) kontenjanı dolu mu? Grup seçilmeden karar verilmez.
  bool get isFull {
    if (needsGroup) return group?.isFull ?? false;
    final left = program?.left;
    return left != null && left <= 0;
  }

  bool get waitlistOpen => needsGroup ? (group?.waitlistOpen ?? false) : (program?.waitlistOpen ?? false);

  /// Gönderim bekleme listesine yazılmakla sonuçlanacak mı?
  bool get willWaitlist => isFull && waitlistOpen && waitlistConsent;

  bool fieldMissing(ApplicationField f) => f.required && answer(f.key).trim().isEmpty;
  bool consentMissing(ApplicationConsent c) => c.required && !consentChecked(c.id);

  /// Zorunlu şart kutu bekliyor. Belge ve yaş gibi beyansız eksikler ön denetim nedenlerinde görünür.
  bool conditionMissing(ConditionItem i) => i.required && i.declarations.isNotEmpty && !conditionMet(i);
  bool documentMissing(RequiredDocument d) => d.required && d.needsUpload && uploadedDocument(d.id) == null;
  bool get swimMissing => requiresSwim && !swimConfirmed;
  bool get waitlistMissing => isFull && waitlistOpen && !waitlistConsent;

  ApplyMissing get missing => ApplyMissing(
    group: needsGroup && group == null,
    confirmation: !confirmed,
    fields: [
      for (final f in fields)
        if (fieldMissing(f)) f.label,
    ],
    consents: [
      for (final c in consentItems)
        if (consentMissing(c)) c.title,
    ],
    declarations: [
      for (final i in conditions?.items ?? const <ConditionItem>[])
        if (conditionMissing(i)) i.title,
    ],
    swim: swimMissing,
    waitlist: waitlistMissing,
    documents: missingDocuments,
  );

  /// Eksiklerin kimlikleri ([ApplyTargetId]), ekrandaki sırayla: hizmet özeti, sorular, onaylar, katılım şartları,
  /// belgeler, bekleme listesi.
  List<String> get missingTargets => [
    if (!confirmed || (needsGroup && group == null)) ApplyTargetId.summary,
    for (final f in fields)
      if (fieldMissing(f)) ApplyTargetId.field(f.key),
    for (final c in consentItems)
      if (consentMissing(c)) ApplyTargetId.consent(c.id),
    for (final i in conditions?.items ?? const <ConditionItem>[])
      if (conditionMissing(i)) ApplyTargetId.condition(i.id),
    if (swimMissing) ApplyTargetId.swim,
    for (final d in requiredDocuments)
      if (documentMissing(d)) ApplyTargetId.document(d.id),
    if (waitlistMissing) ApplyTargetId.waitlist,
  ];

  /// `kayitEylemi: YOK` (ortak karar 0071): vatandaş kendisi kaydolamaz; gönder düğmesi çizilmez.
  bool get noSelfRegistration => program?.action == RegistrationAction.none;

  /// Gönderim personel incelemesine girer (site `basvuru` sayfası `belgeIncelenecek`): program `BASVUR` ya da
  /// incelenecek belge yüklendi → "Başvuruyu gönder".
  bool get submitsForReview => program?.action == RegistrationAction.apply || documentUploads.isNotEmpty;

  /// Ücretli kayıtta belge yüklendi: ödeme şimdi değil, belgeler uygun bulununca (site `basvuru-belge-odeme-notu`).
  bool get paysAfterReview => documentUploads.isNotEmpty && serviceFee > 0 && !feeExempt;

  /// Personele özel programda katılımcı hedef kitlede değil (ortak karar 0078): şartlarda `HEDEF_KITLE` eksik ya da
  /// ön denetim / yer tutma `uygunluk.hedef_kitle` dedi. Beyan ya da belgeyle giderilemez; gönder düğmesi yerine açıklama.
  bool get outsideAudience =>
      (conditions?.outsideAudience ?? false) || audienceBlocked(precheck: precheck, error: submitError);

  bool get blocked =>
      noSelfRegistration ||
      outsideAudience ||
      closedCode != null ||
      precheck?.block != null ||
      (isFull && !waitlistOpen);

  bool get canSubmit =>
      !submitting && !conditionsLoading && !documentsBusy && participant != null && !blocked && missing.isEmpty;

  ApplicationSubmission get submission => ApplicationSubmission(
    programId: args.programId,
    participantId: participantId ?? '',
    sessionId: args.sessionId,
    sessionSale: program?.sessionSale ?? false,
    groupId: needsGroup ? groupId : null,
    answers: {
      for (final f in fields)
        if (answer(f.key).trim().isNotEmpty) f.key: answer(f.key).trim(),
    },
    consents: {
      for (final c in consentItems)
        if (consentChecked(c.id)) c.id: c.hash,
    },
    health: legacyDeclarations && health,
    parentConsent: showParentConsent && parentConsent,
    swimConfirmed: requiresSwim && swimConfirmed,
    declarations: _submittedDeclarations,
    waitlistConsent: willWaitlist,
    documents: documentUploads,
  );

  /// İşaretli kutulardan yalnız sunucunun hâlâ eksik dediği şartlarınki gider: belge yüklenip şart sağlanınca kutular
  /// gizlenir (`condition_parts`), işaretli kalmış beyan (ör. "eşlik edeceğim") görünmeden kayda yazılmamalı.
  Set<String> get _submittedDeclarations => {
    for (final i in conditions?.items ?? const <ConditionItem>[])
      if (i.status != ConditionStatus.met)
        for (final d in i.declarations)
          if (declared(d.code)) d.code,
  };
}

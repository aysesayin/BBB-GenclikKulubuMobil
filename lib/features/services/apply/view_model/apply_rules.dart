import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_conditions.dart';
import '../../../../data/models/services/session.dart';
import 'application_form_view_model.dart';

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
  bool get showParentConsent =>
      legacyDeclarations && (participant?.age ?? ApplicationFormViewModel.adultAge) < ApplicationFormViewModel.adultAge;

  /// Seçili grubun (grupsuz programda programın) kontenjanı dolu mu? Grup seçilmeden karar verilmez.
  bool get isFull {
    if (needsGroup) return group?.isFull ?? false;
    final left = program?.left;
    return left != null && left <= 0;
  }

  bool get waitlistOpen => needsGroup ? (group?.waitlistOpen ?? false) : (program?.waitlistOpen ?? false);

  /// Gönderim bekleme listesine yazılmakla sonuçlanacak mı?
  bool get willWaitlist => isFull && waitlistOpen && waitlistConsent;

  ApplyMissing get missing => ApplyMissing(
    group: needsGroup && group == null,
    fields: [
      for (final f in fields)
        if (f.required && answer(f.key).trim().isEmpty) f.label,
    ],
    consents: [
      for (final c in consentItems)
        if (c.required && !consentChecked(c.id)) c.title,
    ],
    // Belge ve yaş gibi beyansız eksikler ön denetim nedenlerinde görünür.
    declarations: [
      for (final i in conditions?.items ?? const <ConditionItem>[])
        if (i.required && i.declarations.isNotEmpty && !conditionMet(i)) i.title,
    ],
    swim: requiresSwim && !swimConfirmed,
    waitlist: isFull && waitlistOpen && !waitlistConsent,
    documents: missingDocuments,
  );

  bool get blocked =>
      closedCode != null ||
      precheck?.block != null ||
      (isFull && !waitlistOpen) ||
      (group != null && groupUnavailable(group!.id) != null);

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

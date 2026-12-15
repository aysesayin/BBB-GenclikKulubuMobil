import '../../../../data/models/profile/child_approval.dart';

/// Akışın adımı: [pick] bağlı veli seçimi · [code] velinin verdiği kod · [waiting] velinin kendi hesabından onayı.
enum ChildApprovalStep { pick, code, waiting }

/// Hata olmayan bilgi notu: [codeResent] yeni kod gitti · [noCode] veliye kod gönderilemiyor, onayı beklenir ·
/// [stillPending] durum soruldu, veli henüz karar vermedi.
enum ChildApprovalNote { codeResent, noCode, stillPending }

/// Akışın sonu (sheet kapanır, sonuç çocuk listesine yansır): [approved] çocuk bağlandı · [rejected] veli reddetti ·
/// [expired] isteğin süresi doldu · [closed] istek artık geçerli değil (bulunamadı / kapandı) · [cancelled] isteyen
/// iptal etti · [selectionExpired] veli seçiminin süresi doldu · [alreadyLinked] çocuk zaten bağlı · [reconnect]
/// oturumun Bursa Hesabı izni yetmiyor (yeniden giriş).
enum ChildApprovalOutcome { approved, rejected, expired, closed, cancelled, selectionExpired, alreadyLinked, reconnect }

class ChildApprovalResult {
  const ChildApprovalResult(this.outcome, {this.request});

  final ChildApprovalOutcome outcome;

  /// Son okunan istek (onaylandıysa güncel çocuk listesiyle).
  final ChildApprovalRequest? request;
}

/// İsteğin durumunun akıştaki sonucu; veli henüz karar vermediyse null.
ChildApprovalOutcome? childApprovalOutcomeOf(ChildApprovalStatus status) => switch (status) {
  ChildApprovalStatus.pending => null,
  ChildApprovalStatus.approved => ChildApprovalOutcome.approved,
  ChildApprovalStatus.rejected => ChildApprovalOutcome.rejected,
  ChildApprovalStatus.expired => ChildApprovalOutcome.expired,
  ChildApprovalStatus.cancelled => ChildApprovalOutcome.cancelled,
};

/// Akışı bitiren hata kodunun sonucu (seçim geçersiz, istek kapalı ya da yok, çocuk zaten bağlı); diğerlerinde null.
ChildApprovalOutcome? childApprovalEndOf(String? code) => switch (code) {
  ChildApprovalCodes.selectionInvalid => ChildApprovalOutcome.selectionExpired,
  ChildApprovalCodes.closed || ChildApprovalCodes.notFound => ChildApprovalOutcome.closed,
  ChildApprovalCodes.alreadyLinked => ChildApprovalOutcome.alreadyLinked,
  _ => null,
};

/// İki okuma aynı mı ([ChildApprovalRequest] değer eşitliği taşımaz): sessiz yoklama değişmeyen durumda ekranı
/// yeniden çizmez. Çocuk listesi yalnız onaylanınca gelir; liste taşıyan okuma her zaman farklı sayılır.
bool sameChildApprovalRequest(ChildApprovalRequest? a, ChildApprovalRequest b) =>
    a != null &&
    a.id == b.id &&
    a.status == b.status &&
    a.parentMaskedName == b.parentMaskedName &&
    a.phoneEnding == b.phoneEnding &&
    a.codeChannel == b.codeChannel &&
    a.expiresAt == b.expiresAt &&
    a.codeSent == b.codeSent &&
    a.resendSeconds == b.resendSeconds &&
    a.profileId == b.profileId &&
    a.children == null &&
    b.children == null;

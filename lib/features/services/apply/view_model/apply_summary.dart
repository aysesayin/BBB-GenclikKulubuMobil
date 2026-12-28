import '../../../../data/models/services/registration_summary.dart';
import '../../../../data/models/services/session.dart';
import 'application_form_view_model.dart';

/// Ödeme ekranının üstündeki kayıt özeti. Yalnız [ApplicationFormViewModel]'in açık durumunu okur; kişi ve seans
/// program sayfasında seçilmiştir.
extension ApplySummary on ApplicationFormViewModel {
  /// Program, kimin için (ad soyad), dönem, seçilen grup ya da seansın tarihi; program ya da kişi yoksa null.
  RegistrationSummary? get summary {
    final p = program, who = participant;
    if (p == null || who == null) return null;
    return RegistrationSummary(
      title: p.title,
      place: p.facilityName,
      participant: who.fullName,
      forChild: who.relation == Relation.child,
      period: p.termName,
      startsOn: p.startsOn,
      endsOn: p.endsOn,
      group: groups.isEmpty ? null : group,
      slotStart: args.slotStart,
    );
  }

  /// [count] ödemenin `i`.sinin özeti. Veli eşliğinde kayıtlar önce kişinin, sonra velinin kaydıdır; kişinin kaydı
  /// ücretsizken (muafiyet) tek ödeme velinin kaydıdır.
  RegistrationSummary? paymentSummary(int i, int count) {
    final s = summary;
    if (s == null) return null;
    final self = participants.where((x) => x.relation == Relation.self).firstOrNull;
    final parentOnly = count == 1 && feeExempt && (conditions?.parentFee ?? 0) > 0;
    if (self == null || participant?.relation != Relation.child || (i == 0 && !parentOnly)) return s;
    return s.parentOf(self.fullName);
  }
}

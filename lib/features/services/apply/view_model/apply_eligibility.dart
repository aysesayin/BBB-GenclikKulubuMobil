import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_conditions.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Başvuru ekranında katılımcının uygunluğu: sunucunun ön denetimi (engel ve nedenler) ile katılım şartları ve
/// işaretlenen beyanlar. Şartlar ve beyanlar kişiye özgüdür, katılımcı değişince [reset] edilir. Her istek kendi
/// sırasını taşır: arada yenisi başladıysa eski sonuç bırakılır (yükleyiciler false döner). Ekranı yenilemek
/// view model'in işidir.
class ApplyEligibility {
  ApplyEligibility(this._cart, this._facility);

  final CartRepository _cart;
  final FacilityRepository _facility;

  Precheck? _precheck;
  int _precheckSeq = 0;
  ProgramConditions? _conditions;
  bool _conditionsLoading = false;
  int _conditionsSeq = 0;
  final Set<String> _declared = {};

  Precheck? get precheck => _precheck;
  ProgramConditions? get conditions => _conditions;
  bool get conditionsLoading => _conditionsLoading;
  bool declared(String code) => _declared.contains(code);
  bool met(ConditionItem item, {required bool child}) => item.satisfied(_declared, child: child);

  /// Beyan kodu şartlarda yoksa yok sayılır (false).
  bool declare(String code, {required bool value}) {
    if (!(_conditions?.declarationCodes.contains(code) ?? false)) return false;
    value ? _declared.add(code) : _declared.remove(code);
    return true;
  }

  void reset() {
    _conditions = null;
    _declared.clear();
  }

  Future<bool> runPrecheck(String programId, String participantId, {String? groupId, String? sessionId}) async {
    final seq = ++_precheckSeq;
    final r = await _cart.precheck(
      programId: programId,
      participantId: participantId,
      groupId: groupId,
      sessionId: sessionId,
    );
    if (seq != _precheckSeq) return false;
    _precheck = r.dataOrNull;
    return true;
  }

  /// Alınamazsa şartlar boş kalır: ekran sabit beyan kutularına döner.
  Future<bool> loadConditions(String programId, Participant who) async {
    final seq = ++_conditionsSeq;
    _conditionsLoading = true;
    final r = await _facility.programConditions(
      programId,
      participantId: who.id,
      child: who.relation == Relation.child,
    );
    if (seq != _conditionsSeq) return false;
    _conditions = r.dataOrNull;
    _conditionsLoading = false;
    return true;
  }
}

import '../../../../data/models/services/program_extras.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Katılımcıya bağlı yardımcı veri: program sayfasında grupların uygunluğu (`gruplar/uygunluk`, [loadGroups]),
/// başvuru ekranında ön doldurma önerileri (`rezervasyon/basvuru-onerileri`, [loadSuggestions]). İkisi de isteğe bağlı:
/// alınamazsa ekran onsuz çalışır.
class ApplicationAssist {
  ApplicationAssist(this._repo, this.programId);

  final FacilityRepository _repo;
  final String programId;

  Map<String, GroupAvailability> _groups = const {};
  String? _groupsFor;
  Map<String, String> _suggested = const {};
  int _seq = 0;

  /// [personId] için gelen seans uygunluğu (grup kimliği → sunucu kararı); başka kişinin ya da henüz gelmediyse null.
  Map<String, GroupAvailability>? availabilityFor(String personId) =>
      _groupsFor == personId && _groups.isNotEmpty ? _groups : null;

  /// Alanın değeri hâlâ önerilen değerse (kişi değiştirmediyse) true: ekran kaynağını söyler.
  bool isSuggested(String key, String value) => value.isNotEmpty && _suggested[key] == value;

  static String? _childId(Participant who) => who.relation == Relation.child ? who.id : null;

  /// Grupların bu katılımcıya uygunluğu. Daha yeni bir çağrı başladıysa (katılımcı yeniden değişti) false döner ve
  /// hiçbir şey uygulanmaz.
  Future<bool> loadGroups(Participant who) async {
    final seq = ++_seq;
    final r = await _repo.groupAvailability(programId, childId: _childId(who));
    if (seq != _seq) return false;
    _groups = {for (final g in r.dataOrNull ?? const <GroupAvailability>[]) g.groupId: g};
    _groupsFor = who.id;
    return true;
  }

  /// Ön doldurma: [answers] içindeki boş alanlara öneriler yazılır.
  Future<void> loadSuggestions(Participant who, Map<String, String> answers, Iterable<String> fieldKeys) async {
    final r = await _repo.applicationSuggestions(childId: _childId(who));
    _suggested = merge(answers, fieldKeys, previous: _suggested, next: r.dataOrNull ?? const {});
  }

  /// Ön doldurma (site ile aynı): kişinin yazdığına dokunulmaz; boş alan ya da hâlâ önceki öneriyi taşıyan alan yeni
  /// öneriyle dolar, yeni öneri yoksa önceki öneri silinir. [answers] yerinde güncellenir; uygulanan öneriler döner.
  static Map<String, String> merge(
    Map<String, String> answers,
    Iterable<String> fieldKeys, {
    required Map<String, String> previous,
    required Map<String, String> next,
  }) {
    final applied = <String, String>{};
    for (final key in fieldKeys) {
      final current = answers[key]?.trim() ?? '';
      final old = previous[key];
      if (current.isNotEmpty && current != old) continue;
      final value = next[key];
      if (value != null && value.isNotEmpty) {
        answers[key] = value;
        applied[key] = value;
      } else if (old != null) {
        answers.remove(key);
      }
    }
    return applied;
  }
}

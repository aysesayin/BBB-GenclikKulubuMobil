import '../../../../data/models/services/program_extras.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Başvuru ekranının katılımcıya bağlı yardımcı verisi: grupların uygunluğu (`gruplar/uygunluk`) ve form ön
/// doldurma önerileri (`rezervasyon/basvuru-onerileri`). İkisi de isteğe bağlı: alınamazsa ekran eskisi gibi çalışır.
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

  /// Grup bu katılımcıya uygun değilse sunucunun nedeni; uygunsa ya da bilinmiyorsa null.
  GroupAvailability? unavailable(String groupId) => switch (_groups[groupId]) {
    final g? when !g.available => g,
    _ => null,
  };

  /// Alanın değeri hâlâ önerilen değerse (kişi değiştirmediyse) true: ekran kaynağını söyler.
  bool isSuggested(String key, String value) => value.isNotEmpty && _suggested[key] == value;

  /// Katılımcı için iki ucu birlikte çeker; [answers] boş alanlara öneriler yazılır. Daha yeni bir çağrı başladıysa
  /// (katılımcı yeniden değişti) false döner ve hiçbir şey uygulanmaz.
  Future<bool> load(Participant who, Map<String, String> answers, Iterable<String> fieldKeys) async {
    final seq = ++_seq;
    final childId = who.relation == Relation.child ? who.id : null;
    final results = await Future.wait([
      _repo.groupAvailability(programId, childId: childId),
      _repo.applicationSuggestions(childId: childId),
    ]);
    if (seq != _seq) return false;
    final groups = results[0].dataOrNull as List<GroupAvailability>? ?? const [];
    _groups = {for (final g in groups) g.groupId: g};
    _groupsFor = who.id;
    _suggested = merge(answers, fieldKeys, previous: _suggested, next: results[1].dataOrNull as Map<String, String>? ?? const {});
    return true;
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

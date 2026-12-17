import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../data/models/services/sports.dart';
import '../../../../data/repositories/facility_repository.dart';

enum QuotaLevel { plenty, last, full, none }

/// Branş kartında gösterilecek grup + kontenjan seviyesi.
class BranchTile {
  const BranchTile(this.branch, this.offer, [this.programs = const []]);

  final SportBranch branch;

  /// Seçili dönem + yaş grubundaki en çok yeri kalan program (kartta kontenjanı gösterilir); yoksa null.
  final BranchOffer? offer;

  /// Seçili dönem + yaş grubundaki programlar, her biri bir kez (farklı tesis / saat); boşsa [offer].
  final List<BranchOffer> programs;

  /// Karta dokununca açılacak programlar.
  List<BranchOffer> get choices => programs.isNotEmpty ? programs : [?offer];

  QuotaLevel get level => quotaLevelOf(offer?.left);
}

// TODO(varsayım): "Son N" eşiği 3 yer; panelden gelirse API değeri kullanılmalı.
const lastSpotsThreshold = 3;

QuotaLevel quotaLevelOf(int? left) => switch (left) {
      null => QuotaLevel.none,
      0 => QuotaLevel.full,
      final n when n <= lastSpotsThreshold => QuotaLevel.last,
      _ => QuotaLevel.plenty,
    };

/// Seçicide üst dönem başlığı altında dönemler.
typedef TermGroup = ({String name, List<SportTerm> terms});

/// H4 · Spor Okulları: dönem → yaş grubu filtresi → branş ızgarası (+ Tenis sekmesi).
///
/// Seçicide yalnız grubu olan dönemler var (canlıda üst dönemler ve kaydı açılmamış dönemler de gelir); açılışta en
/// çok branşta grubu olan dönem ve tüm yaşlar seçilidir.
class SportsSchoolViewModel extends LoadableViewModel<SportsCatalog> {
  SportsSchoolViewModel(this._repo, {int initialTab = 0}) : _tab = initialTab;

  final FacilityRepository _repo;

  int _tab;
  String? _termId;
  String? _ageGroupId;

  /// 0 → Spor Okulları, 1 → Tenis.
  int get tab => _tab;

  List<SportBranch> get _allBranches => state.dataOrPrevious?.branches ?? const [];
  List<AgeGroup> get ageGroups => state.dataOrPrevious?.ageGroups ?? const [];

  /// Dönemde grubu olan branş sayısı (yaştan bağımsız). Dönem listesi, sıralama ve varsayılan dönem her çizimde bunu
  /// dönem başına defalarca sorar: sonuç katalog değişene kadar saklanır.
  int branchCountOf(String termId) {
    final data = state.dataOrPrevious;
    if (!identical(data, _countsOf)) {
      _countsOf = data;
      _counts.clear();
    }
    return _counts[termId] ??= _allBranches.where((b) => b.offers.any((o) => o.termId == termId)).length;
  }

  SportsCatalog? _countsOf;
  final _counts = <String, int>{};

  /// Seçilebilir dönemler: grubu olanlar; hiçbirinde grup yoksa hepsi.
  List<SportTerm> get terms {
    final all = state.dataOrPrevious?.terms ?? const <SportTerm>[];
    final offered = all.where((t) => branchCountOf(t.id) > 0).toList();
    return offered.isEmpty ? all : offered;
  }

  /// Üst döneme göre gruplu dönemler: çok branşlı grup önce; grup içinde başlangıca, aynı gün başlayanlarda çok
  /// branşlı önce.
  List<TermGroup> get termGroups {
    final byName = <String, List<SportTerm>>{};
    for (final t in terms) {
      byName.putIfAbsent(t.group, () => []).add(t);
    }
    int count(List<SportTerm> ts) => ts.fold(0, (s, t) => s + branchCountOf(t.id));
    final names = byName.keys.toList();
    final order = {for (var i = 0; i < names.length; i++) names[i]: i};
    names.sort((a, b) {
      final c = count(byName[b]!).compareTo(count(byName[a]!));
      return c != 0 ? c : order[a]!.compareTo(order[b]!);
    });
    final far = DateTime(9999);
    int byStart(SportTerm a, SportTerm b) {
      final c = (a.start ?? far).compareTo(b.start ?? far);
      return c != 0 ? c : branchCountOf(b.id).compareTo(branchCountOf(a.id));
    }

    return [
      for (final n in names) (name: n, terms: [...byName[n]!]..sort(byStart)),
    ];
  }

  /// Seçili dönem; seçim listede yoksa (ilk açılış, katalog yenilendi) en çok branşta grubu olan.
  String? get termId {
    final ts = terms;
    if (ts.any((t) => t.id == _termId)) return _termId;
    SportTerm? best;
    for (final t in ts) {
      if (best == null || branchCountOf(t.id) > branchCountOf(best.id)) best = t;
    }
    return best?.id;
  }

  SportTerm? get term {
    final id = termId; // döngüde her dönem için yeniden hesaplanmasın
    return terms.where((t) => t.id == id).firstOrNull;
  }

  /// Seçili yaş grubu; null → tüm yaşlar.
  String? get ageGroupId => ageGroups.any((a) => a.id == _ageGroupId) ? _ageGroupId : null;

  AgeGroup? get ageGroup => ageGroups.where((a) => a.id == ageGroupId).firstOrNull;

  /// Seçili dönemde grubu olan yaş grupları (Spor Okulları seçicisi); Tenis tüm [ageGroups]'u kullanır.
  List<AgeGroup> get termAgeGroups {
    final term = termId;
    final ids = {
      for (final b in _allBranches)
        for (final o in b.offers)
          if (o.termId == term) o.ageGroupId,
    };
    return ageGroups.where((a) => ids.contains(a.id)).toList();
  }

  /// Ekran yeniden açılınca son katalog hemen çizilir; uygulama yeniden açıldıysa diskteki son yanıt.
  @override
  Object? get memoKey => '';

  @override
  SportsCatalog? savedData() => _repo.cachedSportsCatalog();

  @override
  Future<ApiResult<SportsCatalog>> fetch() => _repo.sportsCatalog();

  void setTab(int i) {
    if (i == _tab) return;
    _tab = i;
    notify();
  }

  /// Seçili yaş yeni dönemde yoksa tüm yaşlara dönülür (boş ızgara kalmasın).
  void selectTerm(String id) {
    _termId = id;
    if (_ageGroupId != null && !termAgeGroups.any((a) => a.id == _ageGroupId)) _ageGroupId = null;
    notify();
  }

  /// null → tüm yaşlar.
  void selectAgeGroup(String? id) {
    _ageGroupId = id;
    notify();
  }

  /// Dönemdeki (ve yaş seçiliyse o yaştaki) programlar: kartta en çok yeri kalanın kontenjanı; grubu olan branşlar önce.
  /// Bir program birden çok yaş grubuna düşebilir, listede bir kez yer alır (yeri olanlar önce, sonra tesis adı).
  List<BranchTile> get branches {
    final term = termId, age = ageGroupId;
    final tiles = <BranchTile>[];
    for (final b in _allBranches) {
      final byItem = <String, BranchOffer>{};
      for (final o in b.offers) {
        if (o.termId == term && (age == null || o.ageGroupId == age)) byItem.putIfAbsent(o.itemId, () => o);
      }
      final programs = byItem.values.toList()
        ..sort((x, y) {
          final open = (y.left > 0 ? 1 : 0).compareTo(x.left > 0 ? 1 : 0);
          return open != 0 ? open : x.facility.compareTo(y.facility);
        });
      final best = programs.fold<BranchOffer?>(null, (m, o) => m == null || o.left > m.left ? o : m);
      tiles.add(BranchTile(b, best, programs));
    }
    return [...tiles.where((t) => t.offer != null), ...tiles.where((t) => t.offer == null)];
  }
}

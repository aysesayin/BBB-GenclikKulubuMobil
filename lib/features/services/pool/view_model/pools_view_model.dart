import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/facility.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/repositories/facility_repository.dart';

/// Havuz hizmetlerinin dönemi. Aynı kısa adlı dönemler ("5. Dönem": yetişkin sezonu + spor okulu) tek dönem sayılır.
class PoolTerm {
  const PoolTerm({required this.key, required this.label, this.start, this.end, this.openCount = 0, this.opensAt});

  /// Kısa ad; dönemi olmayan kalemlerde boş.
  final String key, label;
  final DateTime? start, end;

  /// Kaydı açık (antrenörün seçmediği) hizmet sayısı.
  final int openCount;

  /// Kaydı henüz açılmamışsa en erken açılış anı.
  final DateTime? opensAt;
}

/// Yaş sınırı; ikisi de null → sınırsız.
typedef AgeRange = ({int? min, int? max});

/// H1 · Havuzlar: havuz seçimi + seçili havuzun hizmetleri; dönem ve yaşa göre süzülür, önce kaydı açık olanlar.
class PoolsViewModel extends LoadableViewModel<PoolCatalog> {
  PoolsViewModel(this._repo);

  final FacilityRepository _repo;

  String? _selectedId;
  ViewState<List<ServiceItem>> _items = const ViewIdle();
  int _request = 0;
  String? _termKey;
  AgeRange? _age;

  String? get selectedId => _selectedId;
  ViewState<List<ServiceItem>> get items => _items;

  Pool? get selectedPool {
    final pools = state.dataOrNull?.items ?? const <Pool>[];
    for (final p in pools) {
      if (p.id == _selectedId) return p;
    }
    return null;
  }

  List<ServiceItem> get _all => _items.dataOrNull ?? const [];

  static String _keyOf(ServiceItem i) => i.termLabel.isNotEmpty ? i.termLabel : i.termId;

  /// Dönemler başlangıç tarihine göre; hiçbir kalemin dönemi yoksa boş (seçim kutusu çizilmez). Bir çizimde birkaç kez
  /// okunur (seçili dönem, açılış şeridi, seçim kutusu): hizmet listesi değişene kadar saklanır.
  List<PoolTerm> get terms {
    final items = _items;
    if (identical(items, _termsOf)) return _terms;
    _termsOf = items;
    return _terms = _groupTerms();
  }

  ViewState<List<ServiceItem>>? _termsOf;
  List<PoolTerm> _terms = const [];

  List<PoolTerm> _groupTerms() {
    final byKey = <String, List<ServiceItem>>{};
    for (final i in _all) {
      final k = _keyOf(i);
      if (k.isNotEmpty) (byKey[k] ??= []).add(i);
    }
    final list = [
      for (final MapEntry(:key, :value) in byKey.entries)
        PoolTerm(
          key: key,
          label: value.first.termLabel.isNotEmpty ? value.first.termLabel : key,
          start: _min(value.map((i) => i.termStart)),
          end: _max(value.map((i) => i.termEnd)),
          openCount: value.where((i) => i.registrationOpen).length,
          opensAt: _min(value.where((i) => !i.invited && i.registration?.code == RegistrationCode.notYetOpen).map((i) => i.registration?.salesStart)),
        ),
    ];
    final far = DateTime(9999);
    list.sort((a, b) => (a.start ?? far).compareTo(b.start ?? far));
    return list;
  }

  PoolTerm? get term {
    for (final t in terms) {
      if (t.key == _termKey) return t;
    }
    return null;
  }

  /// Seçili dönemdeki farklı yaş sınırları, küçük yaştan büyüğe.
  List<AgeRange> get ageRanges {
    int order(AgeRange a, AgeRange b) {
      final byMin = (a.min ?? 0).compareTo(b.min ?? 0);
      return byMin != 0 ? byMin : (a.max ?? 999).compareTo(b.max ?? 999);
    }

    return <AgeRange>{for (final i in _inTerm) (min: i.minAge, max: i.maxAge)}.toList()..sort(order);
  }

  AgeRange? get age => _age;

  Iterable<ServiceItem> get _inTerm => _termKey == null ? _all : _all.where((i) => _keyOf(i) == _termKey);

  Iterable<ServiceItem> get _filtered => _age == null ? _inTerm : _inTerm.where((i) => i.minAge == _age!.min && i.maxAge == _age!.max);

  /// Kayıt alınan hizmetler: önce kaydı açık olanlar, sonra açılacaklar, sonra diğerleri (sunucu sırası korunur).
  List<ServiceItem> get offered {
    int rank(ServiceItem i) => i.registrationOpen ? 0 : (i.registration?.code == RegistrationCode.notYetOpen ? 1 : 2);
    final list = _filtered.where((i) => !i.invited).toList();
    return [for (var r = 0; r < 3; r++) ...list.where((i) => rank(i) == r)];
  }

  /// Kaydı antrenörün yaptığı programlar (takım, altyapı, gelişim grubu…).
  List<ServiceItem> get invited => _filtered.where((i) => i.invited).toList();

  /// Seçili dönemden sonra kaydı henüz açılmamış ilk dönem ("6. Dönem kaydı … açılıyor").
  PoolTerm? get nextOpening {
    final all = terms;
    final at = all.indexWhere((t) => t.key == _termKey);
    for (final t in all.skip(at + 1)) {
      if (t.opensAt != null) return t;
    }
    return null;
  }

  @override
  Future<ApiResult<PoolCatalog>> fetch() => _repo.pools();

  @override
  bool isEmpty(PoolCatalog data) => data.items.isEmpty;

  /// Havuz listesi ve seçili havuzun hizmetleri bellekte kalır: sayfa yeniden açılınca iki iskelet yerine son veriyle
  /// hemen çizilir, iki istek de arkada tazelenir.
  @override
  Object? get memoKey => '';

  @override
  Future<void> load() async {
    // super.load ilk await'e kadar eşzamanlı çalışır: bellekte havuz listesi varsa durum şimdiden onu gösterir.
    final catalog = super.load();
    // Liste bellekten geldiyse seçili havuzun hizmetleri havuz isteğini beklemeden, onunla aynı anda istenir.
    final items = _selectFrom(state.dataOrNull?.items) ? loadItems() : null;
    await catalog;
    // Bu arada kişi başka havuz seçtiyse onun isteği select'te başladı; seçim yalnız havuz listeden kalktıysa değişir.
    final before = _selectedId;
    if (isDisposed || !_selectFrom(state.dataOrNull?.items)) return;
    if (items != null && _selectedId == before) {
      await items;
    } else {
      await loadItems();
    }
  }

  /// Seçim listede yoksa ilk havuz seçilir; liste boşsa false.
  bool _selectFrom(List<Pool>? pools) {
    if (pools == null || pools.isEmpty) return false;
    if (!pools.any((p) => p.id == _selectedId)) _selectedId = pools.first.id;
    return true;
  }

  Future<void> select(String id) async {
    if (id == _selectedId) return;
    _selectedId = id;
    notify();
    await loadItems();
  }

  void selectTerm(String key) {
    if (key == _termKey) return;
    _termKey = key;
    if (_age != null && !ageRanges.contains(_age)) _age = null;
    notify();
  }

  /// null → tüm yaşlar.
  void selectAge(AgeRange? range) {
    if (range == _age) return;
    _age = range;
    notify();
  }

  Future<void> loadItems() async {
    final id = _selectedId;
    if (id == null) return;
    final request = ++_request;
    final memo = recallPart<List<ServiceItem>>(id);
    _items = memo != null ? ViewSuccess(memo) : const ViewLoading();
    if (memo != null) _pickTerm();
    notify();
    final result = await _repo.items(id);
    if (isDisposed || request != _request) return;
    _items = switch (result) {
      Success(:final data, :final fromCache) => data.isEmpty ? const ViewEmpty() : ViewSuccess(data, fromCache: fromCache),
      Failure(:final error, :final cached) => ViewError(error, cached: cached ?? (error is NetworkException ? memo : null)),
    };
    switch (result) {
      case Success(:final data, fromCache: false):
        rememberPart(id, data.isEmpty ? null : data);
      case Failure(:final error) when error is! NetworkException:
        rememberPart(id, null);
      default:
    }
    _pickTerm();
    notify();
  }

  /// Havuz değişince aynı adlı dönem varsa korunur; yoksa kaydı açık ilk dönem, o da yoksa açılacak ilk dönem, o da
  /// yoksa ilk dönem. Yaş seçimi yeni dönemde yoksa düşer.
  void _pickTerm() {
    final all = terms;
    if (all.isEmpty) {
      _termKey = null;
    } else if (!all.any((t) => t.key == _termKey)) {
      _termKey = (all.where((t) => t.openCount > 0).firstOrNull ?? all.where((t) => t.opensAt != null).firstOrNull ?? all.first).key;
    }
    if (_age != null && !ageRanges.contains(_age)) _age = null;
  }

  static DateTime? _min(Iterable<DateTime?> xs) {
    DateTime? best;
    for (final x in xs) {
      if (x != null && (best == null || x.isBefore(best))) best = x;
    }
    return best;
  }

  static DateTime? _max(Iterable<DateTime?> xs) {
    DateTime? best;
    for (final x in xs) {
      if (x != null && (best == null || x.isAfter(best))) best = x;
    }
    return best;
  }
}

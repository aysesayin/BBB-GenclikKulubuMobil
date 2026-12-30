import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/facility.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/repositories/facility_repository.dart';
import 'pool_filters.dart';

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

/// H1 · Havuzlar: havuz seçimi + seçili havuzun hizmetleri; önce kaydı açık olanlar. Süzgeç sitedeki havuz sayfasıyla
/// aynı (dönem, tür, cinsiyet, kontenjan, gün, saat, ücret sırası; kurallar [PoolFilters]'ta), üstüne yaş.
class PoolsViewModel extends LoadableViewModel<PoolCatalog> {
  PoolsViewModel(this._repo);

  /// Dönem seçimi: kaydı açık dönemler (sitenin varsayılanı) ya da tüm dönemler; diğer değerler dönemin kısa adı.
  static const openTerms = '*acik', allTerms = '*tumu';

  final FacilityRepository _repo;

  String? _selectedId;
  ViewState<List<ServiceItem>> _items = const ViewIdle();
  int _request = 0;
  String? _termKey;
  AgeRange? _age;
  String? _type;
  PoolGender? _gender;
  PoolCapacity? _capacity;
  PoolSort? _sort;
  Set<WeekPart> _parts = const {};
  Set<DayTime> _times = const {};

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

  /// Dönem seçimi: [openTerms], [allTerms] ya da dönemin kısa adı; dönem bilgisi yoksa null.
  String? get termKey => _termKey;

  /// Seçili tek dönem; "Kaydı açık olanlar" ya da "Tüm dönemler" seçiliyse null.
  PoolTerm? get term {
    for (final t in terms) {
      if (t.key == _termKey) return t;
    }
    return null;
  }

  /// Kaydı açık hizmet sayısı (dönem listesindeki "Kaydı açık olanlar" satırı); 0 → satır yok. Dönemsiz programlar da
  /// sayılır: dönem seçilince görünmezler, kaydı açıksa burada görünürler.
  int get openCount => terms.fold(0, (sum, t) => sum + t.openCount) + _all.where((i) => _keyOf(i).isEmpty && i.registrationOpen).length;

  /// Seçili dönemdeki farklı yaş sınırları, küçük yaştan büyüğe.
  List<AgeRange> get ageRanges {
    int order(AgeRange a, AgeRange b) {
      final byMin = (a.min ?? 0).compareTo(b.min ?? 0);
      return byMin != 0 ? byMin : (a.max ?? 999).compareTo(b.max ?? 999);
    }

    return <AgeRange>{for (final i in _inTerm) (min: i.minAge, max: i.maxAge)}.toList()..sort(order);
  }

  AgeRange? get age => _age;
  String? get type => _type;
  PoolGender? get gender => _gender;
  PoolCapacity? get capacity => _capacity;
  PoolSort? get sort => _sort;
  Set<WeekPart> get weekParts => _parts;
  Set<DayTime> get dayTimes => _times;

  /// Tür seçenekleri seçili dönemdeki programlardan (sitedeki gibi yaş ve diğer süzgeçlerden bağımsız sayılır).
  List<PoolTypeOption> get typeOptions => PoolFilters.types(_inTerm, selected: _type);

  Iterable<ServiceItem> get _inTerm {
    final key = _termKey;
    if (key == null || key == allTerms) return _all;
    if (key == openTerms) {
      final open = {for (final t in terms) if (t.openCount > 0) t.key};
      return _all.where((i) => _keyOf(i).isEmpty ? i.registrationOpen : open.contains(_keyOf(i)));
    }
    return _all.where((i) => _keyOf(i) == key);
  }

  Iterable<ServiceItem> get _filtered => _inTerm.where(
        (i) =>
            (_age == null || (i.minAge == _age!.min && i.maxAge == _age!.max)) &&
            PoolFilters.matchesType(i, _type) &&
            PoolFilters.matchesGender(i, _gender) &&
            PoolFilters.matchesCapacity(i, _capacity) &&
            PoolFilters.matchesWhen(i, _parts, _times),
      );

  /// Kayıt alınan hizmetler: önce kaydı açık olanlar, sonra açılacaklar, sonra diğerleri (sunucu sırası korunur).
  /// Ücret sırası seçiliyse ücrete göre, eşit ücrette bu sırayla.
  List<ServiceItem> get offered {
    int rank(ServiceItem i) => i.registrationOpen ? 0 : (i.registration?.code == RegistrationCode.notYetOpen ? 1 : 2);
    final list = _filtered.where((i) => !i.invited).toList();
    return PoolFilters.sorted([for (var r = 0; r < 3; r++) ...list.where((i) => rank(i) == r)], _sort);
  }

  /// Kaydı antrenörün yaptığı programlar (takım, altyapı, gelişim grubu…).
  List<ServiceItem> get invited => _filtered.where((i) => i.invited).toList();

  /// Süzgeçten geçen program sayısı (kayıt alınanlar + antrenörün seçtikleri).
  int get resultCount => _filtered.length;

  /// "Filtrele (N)": alt sayfadaki süzgeçlerden seçili olanlar (yaş dahil; üstteki dönem kutusu sayılmaz).
  int get activeFilterCount => [
        _type != null,
        _age != null,
        _gender != null,
        _capacity != null,
        _sort != null,
        _parts.isNotEmpty,
        _times.isNotEmpty,
      ].where((on) => on).length;

  /// Seçili dönemden sonra kaydı henüz açılmamış ilk dönem ("6. Dönem kaydı … açılıyor"). "Kaydı açık olanlar"da son
  /// açık dönemden sonrası; "Tüm dönemler"de yok.
  PoolTerm? get nextOpening {
    final all = terms;
    final key = _termKey;
    if (key == allTerms) return null;
    final at = key == openTerms ? all.lastIndexWhere((t) => t.openCount > 0) : all.indexWhere((t) => t.key == key);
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

  /// null → tüm türler.
  void selectType(String? type) {
    if (type == _type) return;
    _type = type;
    notify();
  }

  /// null → tümü.
  void selectGender(PoolGender? gender) {
    if (gender == _gender) return;
    _gender = gender;
    notify();
  }

  /// null → tümü.
  void selectCapacity(PoolCapacity? capacity) {
    if (capacity == _capacity) return;
    _capacity = capacity;
    notify();
  }

  /// null → önce kaydı açık olanlar.
  void selectSort(PoolSort? sort) {
    if (sort == _sort) return;
    _sort = sort;
    notify();
  }

  /// Hafta içi / Hafta sonu çoklu seçim: dokunulan parça açılır ya da kapanır.
  void toggleWeekPart(WeekPart part) {
    _parts = _parts.contains(part) ? ({..._parts}..remove(part)) : {..._parts, part};
    notify();
  }

  /// Sabah / Öğle / Akşam çoklu seçim.
  void toggleDayTime(DayTime time) {
    _times = _times.contains(time) ? ({..._times}..remove(time)) : {..._times, time};
    notify();
  }

  /// Alt sayfanın "Temizle"si: tür, yaş, cinsiyet, kontenjan, gün, saat ve sıra; dönem kalır.
  void clearFilters() {
    if (activeFilterCount == 0) return;
    _resetFilters();
    notify();
  }

  /// Boş sonuçtaki "Filtreleri temizle": alt sayfanın seçimleri düşer, dönem varsayılana döner.
  void clearAll() {
    _resetFilters();
    _termKey = _defaultTerm();
    notify();
  }

  void _resetFilters() {
    _type = null;
    _age = null;
    _gender = null;
    _capacity = null;
    _sort = null;
    _parts = const {};
    _times = const {};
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

  /// Havuz değişince seçim yeni havuzda da geçerliyse korunur (aynı adlı dönem, ya da kaydı açık dönemi olan havuzda
  /// "Kaydı açık olanlar"); değilse varsayılan. Yaş seçimi yeni dönemde yoksa düşer; tür sitedeki gibi kalır (0 sayıyla).
  void _pickTerm() {
    final all = terms;
    final key = _termKey;
    final valid = key == allTerms ? all.isNotEmpty : (key == openTerms ? openCount > 0 : all.any((t) => t.key == key));
    if (!valid) _termKey = _defaultTerm();
    if (_age != null && !ageRanges.contains(_age)) _age = null;
  }

  /// Site gibi önce kaydı açık dönemler; hiçbirinin kaydı açık değilse açılacak ilk dönem (açılış şeridiyle), o da
  /// yoksa tüm dönemler. Dönem bilgisi yoksa null.
  String? _defaultTerm() {
    final all = terms;
    if (all.isEmpty) return null;
    if (openCount > 0) return openTerms;
    return all.where((t) => t.opensAt != null).firstOrNull?.key ?? allTerms;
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

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/catalog_repository.dart';

/// Genel takvim (`takvim?tarih=`): sunucu seçilen günün çevresindeki pencereyi döner (panel ayarı, varsayılan ±3 gün).
/// Pencere dışındaki bir gün seçilince o günle yeniden istenir.
class CalendarViewModel extends LoadableViewModel<List<CalendarDay>> {
  CalendarViewModel(this._repo, {DateTime Function()? now}) : _now = now ?? DateTime.now {
    final n = _now();
    _selected = DateTime(n.year, n.month, n.day);
  }

  final CatalogRepository _repo;
  final DateTime Function() _now;

  /// Şeritte gösterilen gün sayısı (bugünden ileri).
  static const stripDays = 21;

  late DateTime _selected;
  DateTime get selected => _selected;

  /// Takvim yeniden açılınca seçili günün (açılışta bugün) penceresi bellekten hemen çizilir, istek arkada tazeler.
  @override
  Object? get memoKey => _selected;

  @override
  Future<ApiResult<List<CalendarDay>>> fetch() => _repo.calendar(date: _selected);

  List<DateTime> get days {
    final n = _now();
    final today = DateTime(n.year, n.month, n.day);
    return [for (var i = 0; i < stripDays; i++) DateTime(today.year, today.month, today.day + i)];
  }

  List<CalendarDay> get _loaded => state.dataOrPrevious ?? const [];

  CalendarDay? _dayOf(DateTime d) => _loaded.where((c) => _same(c.date, d)).firstOrNull;

  bool isSelected(DateTime d) => _same(d, _selected);

  bool hasSessions(DateTime d) => _dayOf(d)?.sessions.isNotEmpty ?? false;

  /// Seçili gün (yüklenen pencerede yoksa null).
  CalendarDay? get selectedDay => _dayOf(_selected);

  List<CalendarSession> get sessions => selectedDay?.sessions ?? const [];

  Future<void> selectDay(DateTime d) async {
    final day = DateTime(d.year, d.month, d.day);
    if (_same(day, _selected)) return;
    _selected = day;
    if (_dayOf(day) != null) {
      notify();
      return;
    }
    await load();
  }

  static bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

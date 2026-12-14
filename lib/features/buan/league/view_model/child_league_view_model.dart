import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../data/repositories/buan_repository.dart';

/// Lig ekranındaki veli bölümü: 18 yaş altı çocukların lige katılımı (`buan/lig/cocuklar`). Çocuk yoksa, uç yoksa ya
/// da liste okunamazsa (misafirde 401) bölüm görünmez; işlem hatası satırında gösterilir.
class ChildLeagueViewModel extends BaseViewModel {
  ChildLeagueViewModel(this._repo);

  final BuanRepository _repo;

  List<BuanChildLeague> _children = const [];
  List<BuanChildLeague> get children => _children;

  String? _busyId;

  /// İşlemi süren çocuk (aynı anda tek işlem).
  String? get busyId => _busyId;

  bool get visible => _children.isNotEmpty;

  Future<void> load() async {
    final r = await _repo.childLeagues();
    if (isDisposed) return;
    // Okunamazsa son liste kalır; ilk yüklemede bölüm gizli.
    if (r case Success(:final data)) {
      _children = List.unmodifiable(data);
      notify();
    }
  }

  /// Veli onayıyla lige al; [districtId] zorunlu.
  Future<AppException?> join(String childId, String districtId) =>
      _act(childId, () => _repo.joinChildLeague(childId, districtId: districtId));

  Future<AppException?> leave(String childId) => _act(childId, () => _repo.leaveChildLeague(childId));

  Future<AppException?> _act(String childId, Future<ApiResult<BuanChildLeague>> Function() call) async {
    if (_busyId != null) return null;
    _busyId = childId;
    notify();
    final r = await call();
    if (isDisposed) return null;
    _busyId = null;
    if (r case Success(:final data)) {
      _children = List.unmodifiable([for (final c in _children) c.childId == childId ? data : c]);
    }
    notify();
    return switch (r) {
      Failure(:final error) => error,
      Success() => null,
    };
  }
}

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../view_model/soon_when_unavailable.dart';

/// E2 · BUAN Pazar: kategori + "Bakiyen yetiyor" filtreleri istemci tarafında da
/// uygulanır (mock sorgu parametrelerini yok sayar).
///
/// Canlıda hediye pazarı kapalıyken ([soon]: `hediye-pazari` etkin değil ya da 503 `hediye.kapali`) sayfa açık durmaz,
/// BU'AN'a döner.
class MarketViewModel extends LoadableViewModel<BuanMarket> with SoonWhenUnavailable<BuanMarket> {
  MarketViewModel(this._repo) {
    _repo.balance.addListener(notify);
  }

  final BuanRepository _repo;

  String? _categoryId;
  bool _affordableOnly = false;

  /// null → "Tümü".
  String? get categoryId => _categoryId;
  bool get affordableOnly => _affordableOnly;
  int get balance => _repo.balance.value ?? 0;

  /// Hediye bakiyesi okundu mu? Canlıda okunmadan başlıktaki çip "0" göstermez.
  bool get hasBalance => _repo.balance.value != null;

  /// Bakiye her yüklemede (çekip yenilemede de) hediye bakiyesinden okunur: canlıda cüzdan ucu yok
  /// (`hediye-bakiyem`); sonradan kazanılan puan da görünür.
  ///
  /// Canlıda pazarın açık olup olmadığı (`hediye-pazari`) katalog ve bakiyeyle birlikte sorulur. Kapalıysa
  /// [UnavailableException] döner ve sayfa kapanır. Bağlantı yoksa çevrimdışı hatası kalır.
  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<BuanMarket>> fetch() async {
    if (!ApiConfig.isLive) {
      final market = _repo.market();
      await _repo.loadGiftBalance();
      return market;
    }
    final (open, market, _) = await (_repo.giftMarketEnabled(), _repo.market(), _repo.loadGiftBalance()).wait;
    final error = market.errorOrNull;
    final closed = (error is MaintenanceException && error.code == 'hediye.kapali') || (!open && error is! NetworkException);
    if (!closed) return market;
    return const Failure(UnavailableException());
  }

  List<BuanRewardCategory> get categories => state.dataOrNull?.categories ?? const [];

  /// Büyük ödül (hero). Panelde işaretli olan; canlı katalogda işaret yok, tasarımdaki kart boş kalmasın diye en
  /// yüksek puanlı, tükenmemiş hediye (en az iki hediye varken; tek hediye hem kartta hem ızgarada tekrarlanmasın).
  BuanReward? get featured {
    final items = state.dataOrNull?.items ?? const <BuanReward>[];
    for (final r in items) {
      if (r.featured) return r;
    }
    if (items.length < 2) return null;
    BuanReward? top;
    for (final r in items) {
      if (r.soldOut) continue;
      if (top == null || r.price > top.price) top = r;
    }
    return top;
  }

  List<BuanReward> get visibleItems => (state.dataOrNull?.items ?? const <BuanReward>[])
      .where((r) => _categoryId == null || r.categoryId == _categoryId)
      .where((r) => !_affordableOnly || canAfford(r))
      .toList();

  bool canAfford(BuanReward r) => r.price <= balance;

  void selectCategory(String? id) {
    if (_categoryId == id) return;
    _categoryId = id;
    notify();
  }

  void setAffordableOnly(bool value) {
    if (_affordableOnly == value) return;
    _affordableOnly = value;
    notify();
  }

  void clearFilters() {
    _categoryId = null;
    _affordableOnly = false;
    notify();
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    super.dispose();
  }
}

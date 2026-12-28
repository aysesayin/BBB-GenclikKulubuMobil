import 'dart:async';
import 'dart:math';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../view_model/soon_when_unavailable.dart';
import 'gift_goal_store.dart';

/// Pazardaki fiyat basamağı: ilk hedefler, orta hedefler, büyük ödüller; tek basamak kalırsa hepsi "Hediyeler".
enum MarketBandKind { first, middle, big, all }

class MarketBand {
  const MarketBand(this.kind, this.items);

  final MarketBandKind kind;

  /// Ucuzdan pahalıya; boş olmaz.
  final List<BuanReward> items;

  int get minPrice => items.first.price;
  int get maxPrice => items.last.price;
}

/// E2 · BUAN Pazar (A tasarımı, 18 Ara 2026): üstte hedef kartı, birden çok kategori varsa kategori süzgeci, hediyeler
/// fiyat basamaklarında. Süzgeç istemci tarafında uygulanır (mock sorgu parametrelerini yok sayar). Teslim türü (Elden
/// teslim · Kargo) süzgeci 28 Ara 2026'da kullanıcı isteğiyle kaldırıldı; geri eklenmez.
///
/// Canlıda hediye pazarı kapalıyken ([soon]: `hediye-pazari` etkin değil ya da 503 `hediye.kapali`) sayfa açık durmaz,
/// BU'AN'a döner.
class MarketViewModel extends LoadableViewModel<BuanMarket> with SoonWhenUnavailable<BuanMarket> {
  MarketViewModel(this._repo, {GiftGoalStore? goals}) : _goals = goals ?? GiftGoalStore(_repo) {
    _repo.balance.addListener(notify);
    _goals.addListener(notify);
  }

  final BuanRepository _repo;
  final GiftGoalStore _goals;

  String? _categoryId;
  int? _pace;

  /// null → "Tümü".
  String? get categoryId => _categoryId;
  int get balance => _repo.balance.value ?? 0;

  /// Hediye bakiyesi okundu mu? Canlıda okunmadan başlıktaki çip "0" göstermez, hedef kartı çizilmez.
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
    unawaited(_loadPace());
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

  Future<void> _loadPace() async {
    final pace = await _goals.dailyPace();
    if (isDisposed || pace == _pace) return;
    _pace = pace;
    notify();
  }

  List<BuanReward> get _all => state.dataOrNull?.items ?? const <BuanReward>[];

  List<BuanRewardCategory> get categories => state.dataOrNull?.categories ?? const [];

  List<BuanReward> get visibleItems => _all.where((r) => _categoryId == null || r.categoryId == _categoryId).toList();

  /// Görünen hediyeler fiyat basamaklarında: en ucuzun 4 katına dek ilk hedefler, 15 katına dek orta, ötesi büyük
  /// ödüller (canlı katalogda 20–80 bin, 120–300 bin, 350 bin – 1,2 milyon). Eşikler bütün katalogdan: süzgeç
  /// değişince hediye basamak değiştirmez. Tek basamak dolu kalırsa başlık "Hediyeler".
  List<MarketBand> get bands {
    final items = [...visibleItems]..sort((a, b) => a.price.compareTo(b.price));
    if (items.isEmpty) return const [];
    final prices = [
      for (final r in _all)
        if (r.price > 0) r.price,
    ];
    final base = prices.isEmpty ? 1 : prices.reduce(min);
    final groups = <MarketBandKind, List<BuanReward>>{};
    for (final r in items) {
      final kind = r.price <= base * 4
          ? MarketBandKind.first
          : r.price <= base * 15
          ? MarketBandKind.middle
          : MarketBandKind.big;
      (groups[kind] ??= []).add(r);
    }
    if (groups.length == 1) return [MarketBand(MarketBandKind.all, items)];
    return [
      for (final kind in [MarketBandKind.first, MarketBandKind.middle, MarketBandKind.big])
        if (groups[kind] case final g?) MarketBand(kind, g),
    ];
  }

  /// Hedef kartındaki hediye (bkz. [GiftGoalStore.pick]); hedef olabilecek hediye yoksa null.
  BuanReward? get goal => GiftGoalStore.pick(_all, balance: balance, chosenId: _goals.goalId);

  /// Hedef seçicide gösterilenler, ucuzdan pahalıya.
  List<BuanReward> get goalChoices => GiftGoalStore.choices(_all);

  /// Hedef kişinin seçtiği mi (değilse en yakın hediye kendiliğinden gösteriliyor).
  bool get goalChosen => goal != null && goal!.id == _goals.goalId;

  /// Son 7 günün günlük kazancı; bilinmiyorsa null.
  int? get pace => _pace;

  int? get daysToGoal => switch (goal) {
    final g? => GiftGoalStore.daysTo(g.price - balance, _pace),
    null => null,
  };

  Future<void> setGoal(String id) => _goals.setGoal(id);

  bool canAfford(BuanReward r) => r.price <= balance;
  int percentOf(BuanReward r) => GiftGoalStore.percent(balance, r.price);

  void selectCategory(String? id) {
    if (_categoryId == id) return;
    _categoryId = id;
    notify();
  }

  void clearFilters() {
    _categoryId = null;
    notify();
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    _goals.removeListener(notify);
    super.dispose();
  }
}

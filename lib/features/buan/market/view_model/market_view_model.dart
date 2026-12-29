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

/// Ürün ızgarasının sırası: bakiyeye en yakın, ucuzdan pahalıya, son kalanlar (azdan çoğa).
enum MarketSort { nearest, cheapest, lastOnes }

/// E2 · BUAN Pazar (M2 tasarımı, 29 Ara 2026): üstte canlı mor bakiye bandı (son 7 günün ve günün kazancı) ve hedef
/// kartı, birden çok kategori varsa kategori süzgeci, sıralama ve iki sütun büyük ürün kartları; "Sana en yakın"da ilk
/// [nearCount] hediye, "Bütün hediyeler" ve büyük ödüller şeridi. Süzgeç istemci tarafında uygulanır (mock sorgu
/// parametrelerini yok sayar). Teslim türü (Elden teslim · Kargo) süzgeci 28 Ara 2026'da kullanıcı isteğiyle kaldırıldı;
/// geri eklenmez.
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
  MarketSort _sort = MarketSort.nearest;
  bool _showAll = false;
  GiftPace? _pace;

  /// "Sana en yakın"da başta gösterilen hediye sayısı.
  static const nearCount = 6;

  /// "Son kalanlar": stokta en çok bu kadar kalmış hediyeler.
  static const lastOnesStock = 5;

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
    final pace = await _goals.recentPace();
    if (isDisposed || pace == _pace) return;
    _pace = pace;
    notify();
  }

  List<BuanReward> get _all => state.dataOrNull?.items ?? const <BuanReward>[];

  List<BuanRewardCategory> get categories => state.dataOrNull?.categories ?? const [];

  List<BuanReward> get visibleItems => _all.where((r) => _categoryId == null || r.categoryId == _categoryId).toList();

  /// Seçili sıra; "Son kalanlar" süzgeçten sonra boş kaldıysa "Sana en yakın" sayılır.
  MarketSort get sort => _sort == MarketSort.lastOnes && !hasLastOnes ? MarketSort.nearest : _sort;

  /// "Son kalanlar" seçeneği yalnız az kalmış hediye varken çizilir.
  bool get hasLastOnes => visibleItems.any(_isLast);

  static bool _isLast(BuanReward r) => !r.soldOut && r.remaining != null && r.remaining! <= lastOnesStock;

  /// Izgaradaki hediyeler, seçili sırayla. En yakın: önce bakiyenin yettikleri (pahalıdan ucuza), sonra yetmeyenler
  /// (ucuzdan pahalıya). Tükenenler hep sonda.
  List<BuanReward> get sorted {
    final open = visibleItems.where((r) => !r.soldOut).toList();
    final gone = visibleItems.where((r) => r.soldOut).toList()..sort(_byPrice);
    switch (sort) {
      case MarketSort.nearest:
        final can = open.where(canAfford).toList()..sort((a, b) => _byPrice(b, a));
        final cannot = open.where((r) => !canAfford(r)).toList()..sort(_byPrice);
        return [...can, ...cannot, ...gone];
      case MarketSort.cheapest:
        return [...open..sort(_byPrice), ...gone];
      case MarketSort.lastOnes:
        return open.where(_isLast).toList()..sort((a, b) {
          final byLeft = a.remaining!.compareTo(b.remaining!);
          return byLeft != 0 ? byLeft : _byPrice(a, b);
        });
    }
  }

  static int _byPrice(BuanReward a, BuanReward b) {
    final byPrice = a.price.compareTo(b.price);
    return byPrice != 0 ? byPrice : a.id.compareTo(b.id);
  }

  /// "Sana en yakın"da liste kısaltılmış mı (altında "Bütün hediyeler" düğmesi). Bir iki hediye için kısaltılmaz.
  bool get collapsed => sort == MarketSort.nearest && !_showAll && visibleItems.length > nearCount + 2;

  /// Kısaltılmış listenin altındaki "Büyük ödüller" şeridi: katalogdaki en ucuzun 15 katından pahalı, ilk
  /// [nearCount] hediyede olmayanlar, ucuzdan pahalıya (canlıda 350 bin – 1,2 milyon). Eşik bütün katalogdan: süzgeç
  /// değişince hediye büyük ödül olmaktan çıkmaz.
  List<BuanReward> get bigPrizes {
    final prices = [
      for (final r in _all)
        if (r.price > 0) r.price,
    ];
    if (prices.isEmpty) return const [];
    final limit = prices.reduce(min) * 15;
    final shown = sorted.take(nearCount).map((r) => r.id).toSet();
    return [
      for (final r in visibleItems)
        if (r.price > limit && !r.soldOut && !shown.contains(r.id)) r,
    ]..sort(_byPrice);
  }

  void selectSort(MarketSort value) {
    if (sort == value) return;
    _sort = value;
    _showAll = false;
    notify();
  }

  void showAll() {
    if (_showAll) return;
    _showAll = true;
    notify();
  }

  /// Hedef kartındaki hediye (bkz. [GiftGoalStore.pick]); hedef olabilecek hediye yoksa null.
  BuanReward? get goal => GiftGoalStore.pick(_all, balance: balance, chosenId: _goals.goalId);

  /// Hedef seçicide gösterilenler, ucuzdan pahalıya.
  List<BuanReward> get goalChoices => GiftGoalStore.choices(_all);

  /// Hedef kişinin seçtiği mi (değilse en yakın hediye kendiliğinden gösteriliyor).
  bool get goalChosen => goal != null && goal!.id == _goals.goalId;

  /// Son 7 günün günlük kazancı; bilinmiyorsa null.
  int? get pace => _pace?.daily;

  /// Son 7 günde kazanılan toplam; bilinmiyorsa (hareketler haftanın tamamını kapsamıyorsa) null.
  int? get weekEarned => _pace?.week;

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
    _sort = MarketSort.nearest;
    _showAll = false;
    notify();
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    _goals.removeListener(notify);
    super.dispose();
  }
}

import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/more_backoff.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/buan/buan_transaction.dart';
import '../../../../data/models/buan/buan_wallet.dart';
import '../../../../data/repositories/buan_repository.dart';

/// Puanlarım (uygulama içi cüzdan): bu sistemde kazanılan puanlar (BU'AN görevi + program tamamlama), toplamlar,
/// sayfalama ve okunabiliyorsa Bursa Hesabı cüzdan bakiyesi.
class PointsViewModel extends BaseViewModel {
  PointsViewModel(this._repo) {
    _repo.balance.addListener(notify);
  }

  final BuanRepository _repo;

  ViewState<List<BuanTransaction>> _state = const ViewIdle();
  ViewState<List<BuanTransaction>> get state => _state;

  /// Bursa Hesabı cüzdanında hediyede harcanabilir bakiye (paylaşılan değer). Okunamadıysa null: özet, bakiyenin
  /// Bursa Hesabı'nda olduğunu yazar.
  int? get balance => _repo.balance.value;

  /// BU'AN özeti (`buan/ozetim`, sitedeki bakiye kutusu): okunduysa özet kartı onu çizer. Uç yoksa (eski sunucu) null:
  /// eski özet (kazanılan + `hediye-bakiyem`).
  BuanSummary? _summary;
  BuanSummary? get summary => _summary;

  /// Özet okunamadı (uç yokluğu değil): kartta "Bakiyen şu an alınamadı." + "Yeniden dene".
  bool _summaryFailed = false;
  bool get summaryFailed => _summary == null && _summaryFailed;

  /// Kişinin kendi yazılmış puanı ve onay/yazım bekleyen BU'AN puanı (ilk sayfadan).
  ({int earned, int pending})? _totals;
  ({int earned, int pending})? get totals => _totals;

  int? _nextPage;
  bool get hasMore => _nextPage != null;

  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  /// Başarısız sayfadan sonra kaydırma hemen yeniden istemez.
  final _more = MoreBackoff();

  int _generation = 0;

  Future<void> load() async {
    final gen = ++_generation;
    _state = ViewLoading(previous: _state.dataOrNull);
    // Yarıda kalan sayfa isteği eski nesle ait; bayrağı burada bırakmazsak sonraki loadMore hiç çalışmaz.
    _loadingMore = false;
    _more.reset();
    notify();
    // Liste bakiyeyi beklemez; bakiye gelince paylaşılan değer üzerinden özete yansır.
    unawaited(_loadBalance());
    final res = await _repo.points();
    if (isDisposed || gen != _generation) return;
    switch (res) {
      case Success(:final data, :final fromCache):
        _totals = (earned: data.earned, pending: data.pending);
        _nextPage = data.nextPage;
        _state = data.items.isEmpty ? const ViewEmpty() : ViewSuccess(data.items, fromCache: fromCache);
      case Failure(:final error):
        _state = ViewError(error, cached: _state.dataOrPrevious);
    }
    notify();
  }

  Future<void> refresh() => load();

  /// Bakiye tek kaynaktan: BU'AN özeti (cüzdan okunduysa harcanabilir puan paylaşılan bakiyeye yazılır). Özet ucu yoksa
  /// cüzdan bakiyesi yalnız hediye pazarı açıkken okunur (`hediye-pazari` → `hediye-bakiyem`); kapalıysa, hesap bağlı
  /// değilse ya da okunamazsa bakiye boş kalır.
  Future<void> _loadBalance() async {
    final r = await _repo.summary();
    if (isDisposed) return;
    switch (r) {
      case Success(:final data):
        _summary = data;
        _summaryFailed = false;
        notify();
        return;
      case Failure(error: UnavailableException() || UnauthorizedException()):
        break;
      case Failure():
        _summaryFailed = true;
        notify();
        return;
    }
    if (await _repo.giftMarketEnabled()) await _repo.loadGiftBalance();
  }

  /// Özet kartındaki "Yeniden dene": yalnız bakiye yeniden okunur.
  Future<void> retrySummary() => _loadBalance();

  /// Liste sonuna yaklaşınca çağrılır.
  Future<void> loadMore() async {
    final current = _state;
    final page = _nextPage;
    if (_loadingMore || page == null || current is! ViewSuccess<List<BuanTransaction>>) return;
    if (_more.blocked) return;
    final gen = _generation;
    _loadingMore = true;
    notify();
    final res = await _repo.points(page: page);
    if (isDisposed || gen != _generation) return;
    _loadingMore = false;
    _more.record(res);
    if (res case Success(:final data)) {
      _nextPage = data.nextPage == page ? null : data.nextPage;
      final seen = current.data.map((t) => t.id).toSet();
      _state = ViewSuccess([...current.data, ...data.items.where((t) => !seen.contains(t.id))]);
    }
    notify();
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    super.dispose();
  }
}

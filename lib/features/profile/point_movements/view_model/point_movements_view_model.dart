import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/more_backoff.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/buan/point_movement.dart';
import '../../../../data/repositories/buan_repository.dart';

/// Puan hareketleri (`/profil/puan-hareketleri`): Bursa Hesabı puanının bütün hareketleri (kazanım, hediye harcaması,
/// iade, süre dolumu), sayfalı; üstte hediyede harcanabilir bakiye.
class PointMovementsViewModel extends BaseViewModel {
  PointMovementsViewModel(this._repo) {
    _repo.balance.addListener(notify);
  }

  /// Hesap Bursa Hesabı'na bağlı değil.
  static const notLinkedCodes = {'hediye.merkez_hesabi_yok', 'hediye.kullanici_bagli_degil'};

  final BuanRepository _repo;

  ViewState<List<PointMovement>> _state = const ViewIdle();
  ViewState<List<PointMovement>> get state => _state;

  /// Harcanabilir bakiye (paylaşılan değer); okunamadıysa null.
  int? get balance => _repo.balance.value;

  AppException? get _error => switch (_state) {
    ViewError(:final error, :final cached) when cached == null => error,
    _ => null,
  };

  /// Pazar / merkez kapalı (503) ya da uç yok: sayfa kapanır.
  bool get soon => switch (_error) {
    MaintenanceException() || UnavailableException() => true,
    _ => false,
  };

  bool get notLinked => notLinkedCodes.contains(_error?.code);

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
    _loadingMore = false;
    _more.reset();
    notify();
    unawaited(_loadBalance());
    final res = await _repo.pointMovements();
    if (isDisposed || gen != _generation) return;
    switch (res) {
      case Success(:final data, :final fromCache):
        _nextPage = data.nextPage;
        _state = data.items.isEmpty ? const ViewEmpty() : ViewSuccess(data.items, fromCache: fromCache);
      case Failure(:final error):
        _state = ViewError(error, cached: _state.dataOrPrevious);
    }
    notify();
  }

  Future<void> refresh() => load();

  Future<void> _loadBalance() async {
    if (await _repo.giftMarketEnabled()) await _repo.loadGiftBalance();
  }

  /// Liste sonuna yaklaşınca çağrılır.
  Future<void> loadMore() async {
    final current = _state;
    final page = _nextPage;
    if (_loadingMore || page == null || current is! ViewSuccess<List<PointMovement>>) return;
    if (_more.blocked) return;
    final gen = _generation;
    _loadingMore = true;
    notify();
    final res = await _repo.pointMovements(page: page);
    if (isDisposed || gen != _generation) return;
    _loadingMore = false;
    _more.record(res);
    if (res case Success(:final data)) {
      _nextPage = data.nextPage == page ? null : data.nextPage;
      final seen = current.data.map((m) => m.id).toSet();
      _state = ViewSuccess([...current.data, ...data.items.where((m) => !seen.contains(m.id))]);
    }
    notify();
  }

  /// Gün başlıkları için ardışık gruplama (liste yeniden eskiye).
  static List<({DateTime day, List<PointMovement> items})> groupByDay(List<PointMovement> items) {
    final out = <({DateTime day, List<PointMovement> items})>[];
    for (final m in items) {
      final t = m.at.toLocal();
      final day = DateTime(t.year, t.month, t.day);
      if (out.isNotEmpty && out.last.day == day) {
        out.last.items.add(m);
      } else {
        out.add((day: day, items: [m]));
      }
    }
    return out;
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    super.dispose();
  }
}

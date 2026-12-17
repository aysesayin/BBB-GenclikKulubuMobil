import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/firm/firm.dart';
import '../../../data/repositories/firm_repository.dart';

/// Firma paneli (`/firma`): yetkilisi olunan firmalar, seçili firmanın kasada okutma fırsatları ve günün kullanımları.
/// Yetkili değilse [state] boş. Kullanımlar ekran görünürken [pollEvery]'de bir yenilenir ([setActive]).
class FirmPanelViewModel extends BaseViewModel {
  FirmPanelViewModel(this._repo, {this.initialFirmId, this.autoPoll = true, this.pollEvery = const Duration(seconds: 5)});

  final FirmRepository _repo;

  /// Davet kabulünden gelince açılacak firma.
  final String? initialFirmId;
  final bool autoPoll;
  final Duration pollEvery;

  ViewState<FirmPanel> _state = const ViewIdle();
  ViewState<FirmPanel> get state => _state;

  List<FirmSummary> _firms = const [];
  List<FirmSummary> get firms => _firms;

  String? _selectedId;
  String? get selectedId => _selectedId;

  List<FirmUsage>? _usages;

  /// Günün kullanımları; henüz okunmadıysa null.
  List<FirmUsage>? get usages => _usages;

  bool _usagesFailed = false;

  /// Son yoklama başarısız (liste eski kalabilir).
  bool get usagesFailed => _usagesFailed;

  Timer? _timer;
  bool _active = false;
  int _generation = 0;

  bool _paused = false;

  /// Kişi otomatik yenilemeyi durdurdu (WCAG 2.2.2): liste yalnız elle (aşağı çekince) yenilenir.
  bool get paused => _paused;

  Future<void> load() async {
    final gen = ++_generation;
    _state = ViewLoading(previous: _state.dataOrNull);
    notify();
    final res = await _repo.loadMemberships();
    if (isDisposed || gen != _generation) return;
    switch (res) {
      case Failure(:final error):
        _state = ViewError(error, cached: _state.dataOrPrevious);
        notify();
      case Success(:final data):
        _firms = data;
        if (data.isEmpty) {
          _selectedId = null;
          _usages = null;
          _state = const ViewEmpty();
          notify();
          return;
        }
        final keep = [_selectedId, initialFirmId].firstWhere((id) => data.any((f) => f.id == id), orElse: () => null);
        await _openFirm(keep ?? data.first.id, gen);
    }
  }

  Future<void> refresh() => load();

  /// Birden çok firmanın yetkilisi: seçilen firmanın paneline geç.
  Future<void> selectFirm(String id) async {
    if (id == _selectedId || !_firms.any((f) => f.id == id)) return;
    final gen = ++_generation;
    _usages = null;
    _state = const ViewLoading();
    notify();
    await _openFirm(id, gen);
  }

  Future<void> _openFirm(String id, int gen) async {
    _selectedId = id;
    final res = await _repo.panel(id);
    if (isDisposed || gen != _generation) return;
    _state = switch (res) {
      Success(:final data) => ViewSuccess(data),
      Failure(:final error) => ViewError(error),
    };
    notify();
    if (res is Success) await loadUsages();
  }

  /// Günün kullanımlarını okur; hata eski listeyi silmez. Yoklamada hiçbir şey değişmediyse bildirim gitmez (liste
  /// her yanıtta yeni nesne olduğundan ekran boşuna yeniden çizilirdi).
  Future<void> loadUsages() async {
    final id = _selectedId;
    if (id == null) return;
    final res = await _repo.usages(id);
    if (isDisposed || id != _selectedId) return;
    switch (res) {
      case Success(:final data):
        if (!_usagesFailed && listEquals(_usages, data)) return;
        _usages = data;
        _usagesFailed = false;
      case Failure():
        if (_usagesFailed) return;
        _usagesFailed = true;
    }
    notify();
  }

  /// Ekran görünürken (uygulama önde, üstünde QR ekranı yok) kullanımları yoklar; değilse durur. Yeniden görünür
  /// olunca beklemeden bir kez okunur (QR'dan dönen yetkili yeni kullanımı hemen görür).
  void setActive(bool value) {
    if (value == _active) return;
    _active = value;
    _restartPolling();
  }

  /// Otomatik yenilemeyi durdurur / sürdürür; sürdürünce beklemeden bir kez okunur.
  void setPaused(bool value) {
    if (value == _paused) return;
    _paused = value;
    _restartPolling();
    notify();
  }

  void _restartPolling() {
    _timer?.cancel();
    _timer = null;
    if (!_active || _paused || !autoPoll) return;
    if (_selectedId != null) unawaited(loadUsages());
    _timer = Timer.periodic(pollEvery, (_) => loadUsages());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

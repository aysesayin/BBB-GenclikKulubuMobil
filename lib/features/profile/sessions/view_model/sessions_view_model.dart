import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/active_session.dart';
import '../../../../data/repositories/profile_repository.dart';

/// Ayarlar › Açık oturumlar: liste, tek oturum kapatma, "diğerlerini kapat".
class SessionsViewModel extends LoadableViewModel<List<ActiveSession>> {
  SessionsViewModel(this._repo);

  final ProfileRepository _repo;

  /// Kapatılmakta olan oturum (`*` = diğerlerinin hepsi).
  String? _busy;
  String? get busy => _busy;

  AppException? _error;
  AppException? get error => _error;

  bool get hasOthers => state.dataOrNull?.any((s) => !s.isCurrent) ?? false;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<ActiveSession>>> fetch() async {
    final r = await _repo.sessions();
    // Bu cihaz başta, sonra en son kullanılan.
    return r.map(
      (list) => [...list]
        ..sort((a, b) {
          if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
          return (b.lastUsed ?? DateTime(0)).compareTo(a.lastUsed ?? DateTime(0));
        }),
    );
  }

  Future<bool> close(String id) => _run(id, () async => (await _repo.closeSession(id)).map((_) => [id]));

  Future<bool> closeOthers() => _run('*', () async {
    final r = await _repo.closeOtherSessions();
    return r.map((_) => [for (final s in state.dataOrNull ?? const <ActiveSession>[]) if (!s.isCurrent) s.id]);
  });

  Future<bool> _run(String key, Future<ApiResult<List<String>>> Function() op) async {
    if (_busy != null) return false;
    _busy = key;
    _error = null;
    notify();
    final r = await op();
    if (isDisposed) return false;
    _busy = null;
    switch (r) {
      case Success(:final data):
        final left = (state.dataOrNull ?? const <ActiveSession>[]).where((s) => !data.contains(s.id)).toList();
        state = left.isEmpty ? const ViewEmpty() : ViewSuccess(left);
        return true;
      case Failure(:final error):
        _error = error;
        notify();
        return false;
    }
  }
}

import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../data/models/auth/first_day_task.dart';
import '../../../data/repositories/auth_repository.dart';
import 'live_first_day.dart';

/// A9 · "İlk günün": kayıt sonrası 3 görevlik kontrol listesi (`GET /auth/first-day`).
/// Tamamlanma durumu cihazda tutulur (`user.firstDay.<id>`); "Keşfet'e geç" onboarding'i kapatır.
///
/// Canlı ([live] verilirse): liste uygulamada, tutar ve tamamlanma sunucudan ([LiveFirstDay]); dokunmak tamamlamaz,
/// açılan ekrandan dönünce ([returned]) yeniden okunur.
class FirstDayViewModel extends LoadableViewModel<List<FirstDayTask>> {
  FirstDayViewModel(this._auth, this._session, {LiveFirstDay? live}) : _live = live;

  final AuthRepository _auth;
  final SessionController _session;
  final LiveFirstDay? _live;

  /// Canlıda sunucuya göre tamamlanmış kalemler.
  Set<String> _liveDone = const {};

  /// Sekme kökleri `go` ile açılır (alt navigasyon), diğer yollar `push` ile üstte açılır.
  static const _tabRoots = {Routes.home, Routes.opportunities, Routes.card, Routes.buan, Routes.profile};

  int _doneTick = 0;

  /// Canlı liste mi (başlık altı notu ve tutarsız kalemler buna göre).
  bool get live => _live != null;

  /// Yenilenirken önceki liste kullanılır (başlıktaki toplam ve ilerleme sıfırlanmasın).
  List<FirstDayTask> get tasks => state.dataOrPrevious ?? const [];

  /// Gösterilen tutarların toplamı; canlıda tutarı bilinmeyen (0) kalem eklenmez.
  int get totalReward => tasks.fold(0, (sum, t) => sum + t.reward);
  int get doneCount => tasks.where((t) => isDone(t.id)).length;
  bool get allDone => tasks.isNotEmpty && doneCount == tasks.length;

  bool isDone(String id) => _live != null ? _liveDone.contains(id) : _auth.isFirstDayDone(id);

  /// Görünüm yeniden çizimi için (cihaz kaydı senkron okunur).
  int get doneTick => _doneTick;

  @override
  Future<ApiResult<List<FirstDayTask>>> fetch() async {
    final live = _live;
    if (live == null) return _auth.firstDayTasks();
    final r = await live.load();
    _liveDone = r.done;
    return Success(r.tasks, fromCache: r.fromCache);
  }

  @override
  bool isEmpty(List<FirstDayTask> data) => data.isEmpty;

  /// Satıra dokunuldu: görev cihazda "yapıldı" sayılır, hedef yol döner.
  /// TODO(varsayım): Gerçek tamamlanma (fırsat yakalandı, QR okundu, davet kabul edildi) sunucu
  /// /buan/tasks ile raporladığında oradan okunacak; şimdilik dokunmak yeterli.
  /// Canlıda dokunmak tamamlamaz: durum sunucudan okunur.
  Future<String> open(FirstDayTask task) async {
    if (_live == null) {
      await _auth.markFirstDayDone(task.id);
      _doneTick++;
      notify();
    }
    return task.route.isEmpty ? Routes.home : task.route;
  }

  /// Üstte açılan ekrandan (QR okut, Davet Et) dönüldü: canlıda tamamlanma ve tutarlar yeniden okunur.
  Future<void> returned() async {
    if (_live != null && !isDisposed) await refresh();
  }

  /// true → `context.go` (sekme kökü), false → `context.push`.
  static bool isTabRoute(String route) => _tabRoots.contains(route);

  /// "Keşfet'e geç": onboarding tamamlandı.
  Future<String> finish() async {
    await _session.markOnboardingSeen();
    return Routes.home;
  }
}

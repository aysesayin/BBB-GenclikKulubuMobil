import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/notifications/app_notification.dart';
import '../../../data/repositories/notification_repository.dart';
import '../unread_notifications.dart';

/// Gün başlıkları: BUGÜN · DÜN · BU HAFTA · DAHA ÖNCE.
enum NotificationGroup { today, yesterday, thisWeek, earlier }

class NotificationSection {
  const NotificationSection(this.group, this.items);
  final NotificationGroup group;
  final List<AppNotification> items;
}

/// B3 · Bildirim merkezi: kategori filtresi, gün grupları, tümünü okundu yap.
///
/// Liste bir kez (tümü) yüklenir, kategori çipleri yalnız ekranda süzer: canlı uç da tümünü getirip istemcide
/// süzüyor. Çip başına yeniden yüklemede eski kategorinin listesi yeni kategoriye göre süzülüp boş kalıyor, yanıt
/// gelene kadar "Hepsi bu kadar" uyarısı bir an görünüp kayboluyordu.
///
/// Aşağı çekip yenilerken de eldeki liste kalır ([ViewLoading.previous]): liste yalnız [ViewSuccess]'ten okunduğunda
/// yanıt gelene kadar boş sayılıyor, kaydırırken "Hepsi bu kadar" gelip gidiyor, "Tümünü okundu yap" sönüyordu.
class NotificationsViewModel extends LoadableViewModel<List<AppNotification>> {
  NotificationsViewModel(this._repo, {DateTime Function()? clock, UnreadNotifications? badge})
    : _clock = clock ?? DateTime.now,
      _badge = badge;

  final NotificationRepository _repo;

  /// Keşfet zilinin rozeti: okundu işaretleri ona da yansır.
  final UnreadNotifications? _badge;
  final DateTime Function() _clock;

  NotificationCategory? _category;

  /// null → Tümü.
  NotificationCategory? get category => _category;

  bool _readingAll = false;
  bool get readingAll => _readingAll;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<List<AppNotification>>> fetch() => _repo.list();

  /// Yeniden yüklemez: eldeki liste hemen süzülür.
  void selectCategory(NotificationCategory? value) {
    if (_category == value) return;
    _category = value;
    notify();
  }

  /// Ekrandaki liste: yenileme sürerken bir önceki yanıt.
  List<AppNotification>? get _items => state.dataOrPrevious;

  /// Seçili kategorideki bildirimler (liste tümü olarak yüklenir).
  List<AppNotification> get visible {
    final all = _items ?? const <AppNotification>[];
    return _category == null ? all : all.where((n) => n.category == _category).toList();
  }

  List<NotificationSection> get sections {
    final now = _clock();
    final map = <NotificationGroup, List<AppNotification>>{};
    for (final n in visible) {
      map.putIfAbsent(groupOf(n.createdAt, now), () => []).add(n);
    }
    return [
      for (final g in NotificationGroup.values)
        if (map[g] case final items?) NotificationSection(g, items),
    ];
  }

  bool get hasUnread => (_items ?? const []).any((n) => n.unread);

  /// İyimser güncelleme; sunucu hatasında eski liste geri yüklenir. Başarı → true.
  /// Yenileme arada taze listeyi getirdiyse hata o listeyi geri almaz (eski "yükleniyor" durumu geri gelmez).
  Future<bool> readAll() async {
    final before = state;
    final data = _items;
    if (data == null || !hasUnread || _readingAll) return false;
    _readingAll = true;
    _replace(before, [for (final n in data) n.copyWith(unread: false)]);
    final optimistic = state;
    final r = await _repo.readAll();
    _readingAll = false;
    if (isDisposed) return false;
    if (r is Failure) {
      if (identical(state, optimistic)) {
        state = before;
      } else {
        notify();
      }
      return false;
    }
    _badge?.clear();
    notify();
    return true;
  }

  /// Satır açıldığında okundu: ekranda ve zilde hemen, kalıcı olarak arkadan (canlıda uç yayında değilse cihazda saklanır).
  /// Kayıt hatası ekranı geri almaz; bildirim sonraki yenilemede yine okunmamış görünebilir.
  Future<void> markRead(String id) async {
    final data = _items;
    if (data == null || !data.any((n) => n.id == id && n.unread)) return;
    _replace(state, [for (final n in data) n.id == id ? n.copyWith(unread: false) : n]);
    _badge?.decrement();
    await _repo.read(id);
  }

  void _replace(ViewState<List<AppNotification>> from, List<AppNotification> next) {
    state = switch (from) {
      ViewSuccess(:final fromCache) => ViewSuccess(next, fromCache: fromCache),
      ViewError(:final error) => ViewError(error, cached: next),
      ViewLoading() => ViewLoading(previous: next),
      _ => ViewSuccess(next),
    };
  }

  static NotificationGroup groupOf(DateTime t, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    // UTC gelen an gece 00.00-03.00 arasında bir önceki güne düşmesin.
    final local = t.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return NotificationGroup.today;
    if (diff == 1) return NotificationGroup.yesterday;
    if (diff < 7) return NotificationGroup.thisWeek;
    return NotificationGroup.earlier;
  }
}

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/home/home_feed.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/home_repository.dart';
import '../../buan/tasks/buan_task_events.dart';

/// Günün saatine göre selam.
enum HomeGreeting { morning, day, evening, night }

/// Keşfet blokları — sırayı panel (`blocks`) belirler.
enum HomeBlock { stories, tasks, banners, shortcuts, projects, deals, events, nearby, league }

/// B1 · Keşfet. Tüm bloklar tek `GET /home` çağrısından gelir.
class HomeViewModel extends LoadableViewModel<HomeFeed> {
  HomeViewModel(this._repo, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    BuanTaskEvents.changes.addListener(_onTasksChanged);
  }

  final HomeRepository _repo;
  final DateTime Function() _clock;

  bool _syncing = false;
  bool _syncAgain = false;

  void _onTasksChanged() => sync();

  /// Bir BU'AN görevi ilerleyince "Bugünün Görevleri" iskelet göstermeden tazelenir; hata ya da önbellek yanıtında eski
  /// veri kalır. Süren yenileme varken gelen olaylar tek bir ek tura birleşir.
  Future<void> sync() async {
    if (isDisposed || state is! ViewSuccess<HomeFeed>) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final r = await fetch();
        if (isDisposed || state.isLoading) return;
        if (r case Success(:final data, :final fromCache) when !fromCache) state = ViewSuccess(data);
      } while (_syncAgain);
    } finally {
      _syncing = false;
    }
  }

  /// Görev kartından açılan ekran: dönünce ilerleme olayı gelmediyse (olay göndermeyen akış) sessizce yenilenir.
  Future<void> openTask(Future<Object?> Function() push) async {
    final since = BuanTaskEvents.changes.value;
    await push();
    if (isDisposed || BuanTaskEvents.changes.value != since) return;
    await sync();
  }

  @override
  void dispose() {
    BuanTaskEvents.changes.removeListener(_onTasksChanged);
    super.dispose();
  }

  /// Panel sıra göndermezse kullanılan varsayılan (tasarımdaki sıra).
  static const defaultOrder = HomeBlock.values;

  ViewError<HomeFeed>? _retryingFrom;

  /// Önbelleksiz hata ekranından "Tekrar dene" sürerken o hata korunur
  /// (skeleton yerine hata görünümü + "Deneniyor…" butonu, tasarım S3).
  ViewError<HomeFeed>? get retryingFrom => _retryingFrom;

  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<HomeFeed>> fetch() => _repo.fetchHome();

  @override
  Future<void> load() async {
    final s = state;
    _retryingFrom = s is ViewError<HomeFeed> && s.cached == null ? s : null;
    try {
      await super.load();
    } finally {
      _retryingFrom = null;
    }
  }

  HomeGreeting get greeting => greetingFor(_clock().hour);

  /// 05–12 günaydın · 12–18 iyi günler · 18–22 iyi akşamlar · 22–05 iyi geceler.
  // TODO(varsayım): Selam saat aralıkları tasarımda tanımlı değil; yukarıdaki dilimler kullanıldı.
  static HomeGreeting greetingFor(int hour) => switch (hour) {
    >= 5 && < 12 => HomeGreeting.morning,
    >= 12 && < 18 => HomeGreeting.day,
    >= 18 && < 22 => HomeGreeting.evening,
    _ => HomeGreeting.night,
  };

  /// Panelin sırası; bilinmeyen/yinelenen anahtarlar atılır. Verisi boş bloklar gizlenir ("Yakında" kartı yok).
  /// `league.nearPromotion` ise lig kartı "Bugünün Görevleri"nin hemen ardına (görev yoksa en başa) alınır.
  /// [access]: çocuk oturumunda izni kapalı bölümün bloğu çizilmez (görevler ve lig BUAN, fırsatlar FIRSAT).
  static List<HomeBlock> blocksOf(HomeFeed f, {ChildAccess access = ChildAccess.adult}) {
    final byName = {for (final b in HomeBlock.values) b.name: b};
    final ordered = f.blocks.isEmpty ? defaultOrder : f.blocks.map((k) => byName[k]).whereType<HomeBlock>().toSet().toList();
    final visible = ordered.where((b) => _hasData(f, b) && _allowed(access, b)).toList();
    if (f.league?.nearPromotion ?? false) {
      visible.remove(HomeBlock.league);
      visible.insert(visible.indexOf(HomeBlock.tasks) + 1, HomeBlock.league);
    }
    return visible;
  }

  /// Gösterilecek içerik (duyuru, etkinlik, görev, fırsat, yakındaki yer, lig, hikâye) yok mu? Kısayollar içerik
  /// sayılmaz. true → Keşfet "burası sakin" kartını gösterir.
  static bool hasNoContent(HomeFeed f, {ChildAccess access = ChildAccess.adult}) =>
      !blocksOf(f, access: access).any((b) => b != HomeBlock.shortcuts && _hasData(f, b));

  static bool _allowed(ChildAccess a, HomeBlock b) => switch (b) {
    HomeBlock.tasks || HomeBlock.league => a.allows(ChildPermission.buan),
    HomeBlock.deals => a.allows(ChildPermission.opportunity),
    _ => true,
  };

  static bool _hasData(HomeFeed f, HomeBlock b) => switch (b) {
    HomeBlock.stories => f.stories.isNotEmpty,
    HomeBlock.tasks => f.tasks.isNotEmpty,
    HomeBlock.banners => f.banners.isNotEmpty,
    HomeBlock.shortcuts => f.shortcuts.isNotEmpty,
    HomeBlock.projects => f.projects.isNotEmpty,
    HomeBlock.deals => f.deals.isNotEmpty,
    HomeBlock.events => f.events.isNotEmpty,
    HomeBlock.nearby => f.nearby != null,
    HomeBlock.league => f.league != null,
  };

  /// Avatar baş harfleri: "Ayşe Su" → "AS" (Türkçe büyük harf).
  static String initialsOf(HomeUser u) {
    String first(String s) => s.trim().isEmpty ? '' : String.fromCharCode(s.trim().runes.first);
    return trUpper(first(u.firstName) + first(u.lastName));
  }

  /// Lig kalan süresi (gün, saat).
  static (int days, int hours) remaining(int secondsLeft) {
    final s = secondsLeft < 0 ? 0 : secondsLeft;
    return (s ~/ 86400, (s % 86400) ~/ 3600);
  }
}

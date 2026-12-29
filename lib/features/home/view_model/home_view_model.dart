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

  /// Yüklenen akışın yetişmeyen ek bölümleri; akış nesnesine bağlı (ekrana konmayan yüklemeninki kendiliğinden düşer).
  final _lateOf = Expando<Map<HomeSection, Future<HomeFeed>>>();

  /// Ekrandaki akışın sırası: yeni akış gelince öncekinin geç bölümleri ve süren BU'AN tazelemesi yok sayılır.
  int _round = 0;

  /// Ekrandaki akışın BU'AN bölümleri yüklendikten sonra tazelendi: geç gelen ilk yanıt artık eskidir.
  bool _buanSynced = false;

  Set<HomeSection> _pending = const {};

  /// Ekrandaki akışta hâlâ beklenen ek bölümler (hikâyelerin yeri bu sırada iskeletle tutulur).
  Set<HomeSection> get pending => _pending;

  void _onTasksChanged() => sync();

  /// Bir BU'AN görevi ilerleyince akışın yalnız BU'AN bölümleri (görev, seri, lig, puan) iskelet göstermeden tazelenir;
  /// hata ya da önbellek yanıtında eski veri kalır. Süren yenileme varken gelen olaylar tek bir ek tura birleşir.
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
        final shown = state;
        if (shown is! ViewSuccess<HomeFeed>) return;
        final round = _round;
        // Ekrandaki akış önbellektense (çevrimdışı açılış) hepsi eskidir, tamamı istenir.
        final r = await (shown.fromCache ? fetch() : _repo.refreshBuan(shown.data));
        if (isDisposed || state.isLoading) return;
        if (r case Success(:final data, :final fromCache) when !fromCache) {
          // Bu arada akışın tamamı yenilendiyse daha yeni olan o; üstüne eski bölümler yazılmaz.
          if (shown.fromCache) {
            if (!identical(state, shown)) return;
            state = ViewSuccess(data);
            _followLate();
          } else if (round == _round) {
            _buanSynced = true;
            // Bu arada gelen geç bölüm (ör. hikâyeler) ekranda kalsın diye yalnız BU'AN bölümleri aktarılır.
            _edit(
              (f) => f.copyWith(
                tasks: data.tasks,
                streak: data.streak ?? f.streak,
                league: data.league ?? f.league,
                wallet: data.wallet ?? f.wallet,
              ),
            );
          }
        }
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
  Future<ApiResult<HomeFeed>> fetch() async {
    final r = await _repo.fetchHome();
    if (r is! Success<HomeFeed>) return r;
    final late = _repo.lateSections(r.data);
    // Yenilemede yetişmeyen bölüm gelene dek ekrandaki hâliyle kalır, kaybolup geri gelmez.
    final shown = state.dataOrPrevious;
    var feed = r.data;
    if (shown != null) {
      for (final section in late.keys) {
        feed = section.copy(feed, shown);
      }
    }
    _lateOf[feed] = late;
    return Success(feed, meta: r.meta, fromCache: r.fromCache);
  }

  /// Ekrana yeni konan akışın yetişmeyen bölümlerini bekler, geleni yerine koyar. Okunamayan bölüm olduğu gibi kalır.
  void _followLate() {
    final s = state;
    if (isDisposed || s is! ViewSuccess<HomeFeed>) return;
    final late = _lateOf[s.data];
    if (late == null) return;
    _lateOf[s.data] = null;
    final round = ++_round;
    _buanSynced = false;
    _pending = late.keys.toSet();
    if (late.isEmpty) return;
    notify();
    for (final MapEntry(key: section, value: arrives) in late.entries) {
      void done(HomeFeed? from) {
        if (isDisposed || round != _round) return;
        _pending = {..._pending}..remove(section);
        _edit((f) => from == null || (section.buan && _buanSynced && !section.isEmptyIn(f)) ? f : section.copy(f, from));
      }

      arrives.then(done, onError: (_) => done(null));
    }
  }

  /// Ekrandaki akışı (yenileme sürerken eski içeriği, hata ekranındaki kayıtlı akışı da) değiştirir.
  void _edit(HomeFeed Function(HomeFeed feed) change) {
    switch (state) {
      case ViewSuccess(:final data, :final fromCache):
        state = ViewSuccess(change(data), fromCache: fromCache);
      case ViewLoading(:final previous?):
        state = ViewLoading(previous: change(previous));
      case ViewError(:final error, :final cached?):
        state = ViewError(error, cached: change(cached));
      default:
        notify();
    }
  }

  @override
  Future<void> load() async {
    final s = state;
    _retryingFrom = s is ViewError<HomeFeed> && s.cached == null ? s : null;
    try {
      await super.load();
    } finally {
      _retryingFrom = null;
    }
    _followLate();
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

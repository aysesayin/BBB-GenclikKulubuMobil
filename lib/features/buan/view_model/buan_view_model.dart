import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../child_profile/child_access_policy.dart';
import '../points/buan_points_store.dart';
import '../tasks/buan_task_events.dart';
import 'buan_task_section.dart';

export 'buan_task_section.dart';

/// E1 ana ekranın tek seferde yüklenen verisi. Canlıda cüzdan ucu yok → [wallet] null; üstteki BU'AN puanı
/// [earned]'dan (ya da paylaşılan harcanabilir bakiyeden) gelir. Seviye / seri okunamazsa o parça çizilmez.
class BuanHomeData {
  const BuanHomeData({this.wallet, this.earned, this.level, this.streak, required this.groups, this.marketOpen = false});

  final BuanWallet? wallet;

  /// Canlı: `puanlarim` kazanılan toplamı; hediye pazarı kapalıyken (harcanabilir bakiye okunamazken) üstte gösterilir.
  final int? earned;

  final BuanLevel? level;
  final BuanStreak? streak;

  /// Sunucunun görev bölümleri (boş bölüm yok).
  final List<BuanTaskGroup> groups;

  /// Canlıda hediye pazarı açık (`hediye-pazari`); mock'ta cüzdanla birlikte hep açık.
  final bool marketOpen;

  /// Pazar sekmesi / düğmesi: yalnız pazar açıkken. Kapalıyken hiç çizilmez ("Yakında" yok).
  bool get showMarket => wallet != null || marketOpen;

  /// Lig / Rozet sekmeleri (Kolay Modda büyük düğmeler): mock'ta cüzdanla, canlıda `buan/lig` ve `buan/rozetler`.
  bool get showSections => wallet != null || ApiConfig.isLive;

  /// Kazan listesi: sunucu görevleri, bölümleriyle ve değişmeden. Sunucuda olmayan görev türü çizilmez.
  List<BuanTaskSection> get earnSections => BuanTaskSection.of(groups);

  /// Tüm bölümlerdeki sunucu görevleri tek listede (Kolay Mod).
  List<BuanTask> get allTasks => [for (final g in groups) ...g.tasks];
}

/// E1 · BUAN ana + Kazan. Cüzdan, seviye, seri ve görevleri paralel yükler;
/// paylaşılan bakiyeyi dinler (takas sonrası hero eski → yeni sayar). Ekran sekme kabuğunda canlı kalır, görev
/// ekranları üstte açılır: bir görev sunucuda ilerleyince ([BuanTaskEvents]) liste ve puan iskelet göstermeden tazelenir.
class BuanViewModel extends LoadableViewModel<BuanHomeData> {
  /// [points] verilmezse (test) ekranın kendi deposu: sayı yine aynı kuralla okunur.
  BuanViewModel(this._repo, {BuanPointsStore? points}) : _points = points ?? BuanPointsStore(_repo), _ownsPoints = points == null {
    _points.addListener(notify);
    BuanTaskEvents.changes.addListener(_onTaskChanged);
  }

  final BuanRepository _repo;
  final BuanPointsStore _points;
  final bool _ownsPoints;

  /// Sessiz yenileme sürüyor; o sırada gelen yeni olay [_syncAgain] ile bir tur daha ister.
  bool _syncing = false;
  bool _syncAgain = false;

  /// Üstteki BU'AN puanı: her sayfayla aynı sayı ([BuanPointsStore.balance]: paylaşılan bakiye, yoksa cüzdan, o da
  /// yoksa kazanılan toplam). Hiçbiri okunamazsa null (sayının yerinde iskelet). Aşağı çekip yenilerken eski değer kalır.
  int? get balance => _points.balance ?? _data?.wallet?.balance ?? _data?.earned;

  /// BU'AN özeti (`buan/ozetim`; hero'daki bakiye kutusu). Uç yoksa null: hero eski türetilmiş [balance]'ı çizer.
  BuanSummary? get summary => _points.summary;

  /// Özet hiç okunamadı: kutuda "Bakiyen şu an alınamadı." + "Yeniden dene".
  bool get summaryFailed => _points.summaryFailed;

  /// Kutudaki "Yeniden dene": yalnız puan yeniden okunur (görev listesi iskelete düşmez).
  Future<void> retrySummary() async {
    await _points.refresh();
  }

  /// Kazanılmış ama hesaba henüz yüklenmemiş puan (ekranda ayrı uyarı yok; ayrıntı Puanlarım'da).
  int get pendingPoints => _points.pending;

  /// Hangi puanların yüklenmediği (görev adı, miktar, durum).
  List<BuanPendingItem> get pendingItems => _points.pendingItems;

  /// Gösterilen veri: yenileme sürerken (ViewLoading) önceki içerik.
  BuanHomeData? get _data => state.dataOrPrevious;

  void _onTaskChanged() => sync();

  /// Sessiz yenileme: ekrandaki veri yanıt gelene kadar kalır (iskelet, geçiş ya da kaydırma sıfırlanması yok); yalnız
  /// taze yanıt yazılır (hata ya da önbellek → eski veri kalır). Fetch cüzdanı / Bursa Hesabı bakiyesini / kazanılan
  /// toplamı da yeniden okur, hero güncellenir. Veri yoksa (hata ekranı) normal yükleme; ilk yükleme ya da aşağı çekip
  /// yenileme sürüyorsa o yükleme yeterli.
  Future<void> sync() async {
    if (isDisposed) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    if (state.isLoading) return;
    if (state.dataOrNull == null) return load();
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final r = await fetch();
        if (isDisposed) return;
        if (state.isLoading) return;
        if (r case Success(:final data, :final fromCache) when !fromCache) state = ViewSuccess(data);
      } while (_syncAgain);
    } finally {
      _syncing = false;
    }
  }

  /// Görev kartına dokunuş: [push] görev ekranını açar, dönünce liste tazelenir. Ekran ilerlemeyi bildirdiyse
  /// ([BuanTaskEvents]) yenileme zaten yapıldı; bildirmediyse (ör. olay göndermeyen akış) burada sessizce yenilenir.
  Future<void> openTask(Future<Object?> Function() push) async {
    final since = BuanTaskEvents.changes.value;
    await push();
    if (isDisposed || BuanTaskEvents.changes.value != since) return;
    await sync();
  }

  /// Görev listesinin hatası ekranı hataya düşürür. Cüzdan, seviye ya da seri ucu okunamazsa
  /// ([UnavailableException]) ya da oturum isterse ([UnauthorizedException]: misafir; görev listesi oturumsuz da gelir)
  /// o parça çizilmez; bunlardan gelen başka hata yine ekranı hataya düşürür.
  @override
  Object? get memoKey => '';

  @override
  Future<ApiResult<BuanHomeData>> fetch() async {
    // Puan (cüzdan / Bursa Hesabı bakiyesi / kazanılan ve yolda toplam) ortak depodan, görevlerle aynı turda.
    final (level, streak, tasks, points) = await (_repo.level(), _repo.streak(), _repo.tasks(), _points.refresh()).wait;
    final (:wallet, :marketOpen, :earned) = points;
    if (tasks case Failure(:final error)) return Failure(error);
    final extras = <ApiResult<Object>>[wallet, level, streak];
    for (final r in extras) {
      if (r case Failure(:final error) when error is! UnavailableException && error is! UnauthorizedException) return Failure(error);
    }
    final groups = [...?tasks.dataOrNull].where((g) => g.tasks.isNotEmpty).toList();
    return Success(
      BuanHomeData(
        wallet: wallet.dataOrNull,
        earned: earned,
        level: level.dataOrNull,
        streak: streak.dataOrNull,
        groups: groups,
        marketOpen: marketOpen,
      ),
      fromCache: [...extras, tasks].any((r) => r is Success<Object> && r.fromCache),
    );
  }

  /// Tüm bölümlerdeki sunucu görevleri tek listede (yenileme sürerken önceki veriden).
  List<BuanTask> get allTasks => _data?.allTasks ?? const [];

  /// Çocuk oturumunda kapalı ekrana giden görevler listede yok: davet (`davet-baglantim` YETISKIN) ve anket
  /// (`anket/*` YETISKIN) görevleri ve yolu erişimle kapalı her görev. Yetişkinde hepsi görünür.
  static const childHiddenTypes = {BuanTaskType.invite, BuanTaskType.survey};

  static bool visibleFor(ChildAccess access, BuanTask task) =>
      !access.isChild || (!childHiddenTypes.contains(task.type) && !ChildAccessPolicy.blocks(access, routeFor(task)));

  /// Görev kartının gideceği ekran. Kilitli / tamamlanmış görevler ve kendi akışı
  /// olmayan türler (Takip Et, Gönül Dostu, BİKO, Fikrin ile Kazan, bilinmeyen)
  /// genel görev detayına (`Routes.task`) gider; orada durum ve kurallar gösterilir.
  static String routeFor(BuanTask task) {
    // Oyunlar puanı alınmış günde de oynanır: kart her durumda Oyunlar sayfasını açar.
    if (task.type == BuanTaskType.games) return Routes.games;
    // Canlıda olayla tamamlanan görev (anket, merkeze geliş, davet, adım …): detayda nasıl kazanıldığı yazar.
    if (task.isLocked || task.isDone) return Routes.task(task.id);
    // Adım görevi kendi ekranında (Apple Sağlık / Health Connect), izle kazan oynatıcıda; diğer olay görevleri detayda
    // nasıl kazanıldığını yazar.
    if (task.automatic && task.type != BuanTaskType.steps && task.type != BuanTaskType.watch) return Routes.task(task.id);
    return switch (task.type) {
      BuanTaskType.watch => Routes.watchEarnFor(task.id),
      BuanTaskType.steps => Routes.steps,
      BuanTaskType.quiz => Routes.quizFor(task.id),
      BuanTaskType.invite => Routes.invite,
      BuanTaskType.photo => Routes.photoReportFor(task.id),
      BuanTaskType.spin => Routes.dailySpin,
      BuanTaskType.qr => Routes.qrScan,
      BuanTaskType.follow ||
      BuanTaskType.volunteer ||
      BuanTaskType.biko ||
      BuanTaskType.idea ||
      BuanTaskType.declare ||
      BuanTaskType.survey ||
      BuanTaskType.attend ||
      BuanTaskType.appLogin ||
      BuanTaskType.games ||
      BuanTaskType.unknown => Routes.task(task.id),
    };
  }

  @override
  void dispose() {
    BuanTaskEvents.changes.removeListener(_onTaskChanged);
    _points.removeListener(notify);
    if (_ownsPoints) _points.dispose();
    super.dispose();
  }
}

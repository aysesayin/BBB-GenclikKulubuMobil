import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../data/repositories/buan_repository.dart';
import 'buan_soon_task.dart';

export 'buan_soon_task.dart';

/// E1 ana ekranın tek seferde yüklenen verisi. Canlıda cüzdan ucu yok → [wallet] null; üstteki BU'AN puanı
/// [earned]'dan (ya da paylaşılan harcanabilir bakiyeden) gelir. Seviye / seri ucu yoksa tasarımdaki yerinde
/// "Yakında" çizilir ([soon]).
class BuanHomeData {
  const BuanHomeData({
    this.wallet,
    this.earned,
    this.level,
    this.streak,
    required this.groups,
    this.soon = false,
    this.soonTasks = const [],
  });

  final BuanWallet? wallet;

  /// Canlı: `puanlarim` kazanılan toplamı; hediye pazarı kapalıyken (harcanabilir bakiye okunamazken) üstte gösterilir.
  final int? earned;

  final BuanLevel? level;
  final BuanStreak? streak;

  /// Sunucunun görev bölümleri (boş bölüm yok).
  final List<BuanTaskGroup> groups;

  /// Cüzdan, seviye ya da seri ucu yok ([UnavailableException]): seviye pill'i, seri satırı ve Pazar / Lig / Rozet
  /// sekmeleri tasarımdaki yerinde "Yakında" çizilir. Mağaza derlemesinde (`YAKINDA=false`) false → çizilmez.
  final bool soon;

  /// Canlıda karşılığı olmayan tasarım görevleri (sunucuda o türden görev yoksa); [earnSections]'ta bölümlerine düşer.
  final List<BuanSoonTask> soonTasks;

  /// Pazar / Lig / Rozet bölümleri (sekmeler; Kolay Modda üç büyük buton): mock'ta cüzdanla, canlıda "Yakında" ile.
  bool get showSections => wallet != null || soon;

  /// Kazan listesi: sunucu görevleri önce ve değişmeden; "Yakında" görevleri tasarımdaki bölümlerinde, ardından.
  List<BuanTaskSection> get earnSections => BuanTaskSection.merge(groups, soonTasks);
}

/// E1 · BUAN ana + Kazan. Cüzdan, seviye, seri ve görevleri paralel yükler;
/// paylaşılan bakiyeyi dinler (takas sonrası hero eski → yeni sayar).
class BuanViewModel extends LoadableViewModel<BuanHomeData> {
  BuanViewModel(this._repo) {
    _repo.balance.addListener(notify);
  }

  final BuanRepository _repo;

  /// Üstteki BU'AN puanı: paylaşılan bakiye (canlıda hediye pazarı açıkken Bursa Hesabı harcanabilir puanı), yoksa
  /// yüklenen cüzdan, o da yoksa (canlı) kazanılan toplam. Hiçbiri okunamazsa null (sayının yerinde iskelet).
  int? get balance => _repo.balance.value ?? state.dataOrNull?.wallet?.balance ?? state.dataOrNull?.earned;

  /// Görev listesinin hatası ekranı hataya düşürür. Cüzdan, seviye ve seri uçları canlıda yok
  /// ([UnavailableException]) → o parçalar "Yakında" çizilir (yer tutucular gizliyse hiç çizilmez); bunlardan gelen
  /// başka hata yine ekranı hataya düşürür. Canlıda tasarımdaki İzle / Cevapla / Fikir / Çek görevleri sunucuda yoksa
  /// "Yakında" kartı olarak eklenir.
  @override
  Future<ApiResult<BuanHomeData>> fetch() async {
    final (wallet, level, streak, tasks) = await (_repo.wallet(), _repo.level(), _repo.streak(), _repo.tasks()).wait;
    if (tasks case Failure(:final error)) return Failure(error);
    // Canlıda cüzdan ucu yok: puan Bursa Hesabı'ndan (pazar açıksa harcanabilir), değilse `puanlarim` toplamı.
    int? earned;
    if (wallet case Failure(error: UnavailableException())) {
      if (await _repo.giftMarketEnabled()) await _repo.loadGiftBalance();
      if (_repo.balance.value == null) earned = (await _repo.points()).dataOrNull?.earned;
    }
    final extras = <ApiResult<Object>>[wallet, level, streak];
    for (final r in extras) {
      if (r case Failure(:final error) when error is! UnavailableException) return Failure(error);
    }
    final groups = [...?tasks.dataOrNull].where((g) => g.tasks.isNotEmpty).toList();
    final placeholders = !ApiConfig.hideComingSoon;
    return Success(
      BuanHomeData(
        wallet: wallet.dataOrNull,
        earned: earned,
        level: level.dataOrNull,
        streak: streak.dataOrNull,
        groups: groups,
        soon: placeholders && extras.any((r) => r is Failure<Object>),
        soonTasks: placeholders && ApiConfig.isLive ? BuanSoonTask.missingIn([for (final g in groups) ...g.tasks]) : const [],
      ),
      fromCache: [...extras, tasks].any((r) => r is Success<Object> && r.fromCache),
    );
  }

  /// Tüm bölümlerdeki sunucu görevleri tek listede.
  List<BuanTask> get allTasks => [for (final g in state.dataOrNull?.groups ?? const <BuanTaskGroup>[]) ...g.tasks];

  /// Görev kartının gideceği ekran. Kilitli / tamamlanmış görevler ve kendi akışı
  /// olmayan türler (Takip Et, Gönül Dostu, BİKO, Fikrin ile Kazan, bilinmeyen)
  /// genel görev detayına (`Routes.task`) gider; orada durum ve kurallar gösterilir.
  static String routeFor(BuanTask task) {
    // Canlıda olayla tamamlanan görev (anket, merkeze geliş, davet, adım …): detayda nasıl kazanıldığı yazar.
    if (task.isLocked || task.isDone) return Routes.task(task.id);
    // Adım görevi kendi ekranında (Apple Sağlık / Health Connect); diğer olay görevleri detayda nasıl kazanıldığını yazar.
    if (task.automatic && task.type != BuanTaskType.steps) return Routes.task(task.id);
    return switch (task.type) {
      BuanTaskType.watch => Routes.watchEarn,
      BuanTaskType.steps => Routes.steps,
      BuanTaskType.quiz => Routes.quiz,
      BuanTaskType.invite => Routes.invite,
      BuanTaskType.photo => Routes.photoReport,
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
      BuanTaskType.unknown => Routes.task(task.id),
    };
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    super.dispose();
  }
}

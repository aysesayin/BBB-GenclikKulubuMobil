import '../../../core/base/base_view_model.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../data/repositories/buan_repository.dart';

/// E1 ana ekranın tek seferde yüklenen verisi. Canlıda cüzdan, seviye ve seri bu sistemde yok (puan Bursa Hesabı
/// cüzdanına yazılır) → null: ekran bakiye yerine cüzdan notunu çizer, Pazar / Lig / Rozetler gizlenir.
class BuanHomeData {
  const BuanHomeData({this.wallet, this.level, this.streak, required this.groups});

  final BuanWallet? wallet;
  final BuanLevel? level;
  final BuanStreak? streak;
  final List<BuanTaskGroup> groups;
}

/// E1 · BUAN ana + Kazan. Cüzdan, seviye, seri ve görevleri paralel yükler;
/// paylaşılan bakiyeyi dinler (takas sonrası hero eski → yeni sayar).
class BuanViewModel extends LoadableViewModel<BuanHomeData> {
  BuanViewModel(this._repo) {
    _repo.balance.addListener(notify);
  }

  final BuanRepository _repo;

  /// Güncel bakiye: paylaşılan değer, yoksa yüklenen cüzdan. Cüzdan yoksa (canlı) null.
  int? get balance => _repo.balance.value ?? state.dataOrNull?.wallet?.balance;

  /// Görev listesinin hatası ekranı hataya düşürür. Cüzdan, seviye ve seri uçları canlıda yok
  /// ([UnavailableException]) → o bölümler çizilmez; bunlardan gelen başka hata yine ekranı hataya düşürür.
  @override
  Future<ApiResult<BuanHomeData>> fetch() async {
    final (wallet, level, streak, tasks) = await (_repo.wallet(), _repo.level(), _repo.streak(), _repo.tasks()).wait;
    if (tasks case Failure(:final error)) return Failure(error);
    final extras = <ApiResult<Object>>[wallet, level, streak];
    for (final r in extras) {
      if (r case Failure(:final error) when error is! UnavailableException) return Failure(error);
    }
    return Success(
      BuanHomeData(
        wallet: wallet.dataOrNull,
        level: level.dataOrNull,
        streak: streak.dataOrNull,
        groups: [...?tasks.dataOrNull].where((g) => g.tasks.isNotEmpty).toList(),
      ),
      fromCache: [...extras, tasks].any((r) => r is Success<Object> && r.fromCache),
    );
  }

  /// Tüm bölümlerdeki görevler tek listede (Kolay Mod).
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

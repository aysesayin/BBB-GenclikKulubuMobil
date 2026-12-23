import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../data/models/buan/buan_transaction.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../data/repositories/buan_repository.dart';
import '../tasks/buan_task_events.dart';

/// [BuanPointsStore.refresh] sonucu: BU'AN ana ekranının da kullandığı ham parçalar.
typedef BuanPointsRead = ({ApiResult<BuanWallet> wallet, bool marketOpen, int? earned});

/// Hesaba henüz yüklenmemiş tek puan: görev adı, miktar; [needsApproval] panel onayı bekliyor (değilse yükleniyor).
@immutable
class BuanPendingItem {
  const BuanPendingItem({required this.title, required this.amount, this.needsApproval = false});

  final String title;
  final int amount;
  final bool needsApproval;

  @override
  bool operator ==(Object other) =>
      other is BuanPendingItem && other.title == title && other.amount == amount && other.needsApproval == needsApproval;

  @override
  int get hashCode => Object.hash(title, amount, needsApproval);
}

/// Her sayfanın gösterdiği BU'AN puanı tek yerde: ana sayfa çipi, BU'AN, Kolay Mod, Kartım, hediye pazarı ve
/// Puanlarım aynı sayıyı ve aynı "yolda" puanını okur.
///
/// Tek kaynak BU'AN özetidir ([summary], canlı `buan/ozetim`; sitedeki bakiye kutusuyla aynı sayılar). Gösterilen puan:
/// paylaşılan bakiye ([BuanRepository.balance]; özet ya da `hediye-bakiyem` cüzdanı okuduysa harcanabilir puan), yoksa
/// cüzdan (mock), o da yoksa bu sitede yazılmış toplam (özetin `toplamKazanilan`'ı; özet ucu yoksa `puanlarim`
/// `kazanilanToplam`). Yolda puan ([pending]): kazanılmış ama hesaba henüz yazılmamış ya da onay bekleyen (özetin
/// `onayBekleyen`'i; yoksa `bekleyenToplam`). Sunucu puanı merkeze
/// toplu yazdığı için bir süre sayılar tutmaz; o sürede sayfalar "24 saat içinde yüklenecek" uyarısını gösterir.
class BuanPointsStore extends ChangeNotifier {
  /// [session] oturum değişince bildirir, [userId] oturumdaki kullanıcıyı verir: kullanıcı değişince eski kişinin
  /// sayıları silinir.
  BuanPointsStore(this._repo, {Listenable? session, String? Function()? userId}) : _userId = userId ?? _noUser {
    _owner = _userId();
    _session = session?..addListener(_onSession);
    _repo.balance.addListener(notifyListeners);
  }

  final BuanRepository _repo;
  final String? Function() _userId;
  Listenable? _session;
  String? _owner;

  int? _walletBalance;
  int? _earned;
  int _pending = 0;

  /// Son okunan özet; okunamazsa eski değer kalır. Uç yoksa (eski sunucu) hiç dolmaz.
  BuanSummary? _summary;
  bool _summaryFailed = false;

  /// `puanlarim` ilk sayfasındaki yüklenmemiş satırlar (yeniden eskiye; çocuğun hesabına yazılanlar hariç).
  List<BuanPendingItem> _pendingRows = const [];
  DateTime? _readAt;
  Future<BuanPointsRead>? _inFlight;

  /// Sunucunun henüz işlemediği kazanım önizlemeleri (ör. anket yanıtının `buanKazanim`'ı): sunucu olayı dakikada bir
  /// işler, puan ancak sonra "yolda" görünür. Önizleme uyarıyı hemen gösterir; sunucu puanı yolda ya da bakiyede
  /// gösterince (toplam artınca) ya da [_expectFor] dolunca düşer — iki kez sayılmaz.
  final List<({int amount, String title, DateTime at})> _expected = [];
  static const _expectFor = Duration(minutes: 10);

  static String? _noUser() => null;

  /// Uygulamanın ortak deposu; kayıtlı değilse (widget testi) null: sayfa kendi kuralıyla çizer, uyarı çıkmaz.
  static BuanPointsStore? get shared => sl.isRegistered<BuanPointsStore>() ? sl<BuanPointsStore>() : null;

  /// Gösterilen BU'AN puanı; hiç okunamadıysa null (sayının yerinde iskelet, sahte sayı yok).
  int? get balance => _repo.balance.value ?? _walletBalance ?? _earned;

  /// BU'AN özeti (bakiye kutusu); okunmadıysa ya da uç yoksa null (sayfa eski türetmeyle çizer).
  BuanSummary? get summary => _summary;

  /// Özet hiç okunamadı (ağ / sunucu hatası; uç yokluğu değil): kutu "Bakiyen şu an alınamadı." + "Yeniden dene".
  bool get summaryFailed => _summary == null && _summaryFailed;

  /// Kazanılmış ama hesaba henüz yüklenmemiş puan (0 → uyarı yok).
  int get pending => _pending + _expected.fold(0, (sum, e) => sum + e.amount);

  /// Yüklenmemiş puanların ayrıntısı (yeniden eskiye): önce önizlemeler (ör. az önce gönderilen anket), sonra
  /// sunucunun satırları. Sunucu bekleyen toplamı bütün satırları kapsar; burada yalnız ilk sayfadakiler var.
  List<BuanPendingItem> get pendingItems => [
    for (final e in _expected.reversed) BuanPendingItem(title: e.title, amount: e.amount),
    ..._pendingRows,
  ];

  /// Sunucunun gördüğü toplam (gösterilen + yolda); bilinmiyorsa null.
  int? get _serverTotal => switch (balance) {
    final int b => b + _pending,
    null => null,
  };

  /// Kazanım önizlemesi geldi (puan sunucuda olayla, biraz sonra işlenir): "yolda" uyarısı ve ayrıntıdaki [title]
  /// (ör. anketin adı) hemen görünür.
  void expect(int amount, {required String title}) {
    if (amount <= 0) return;
    _expected.add((amount: amount, title: title, at: DateTime.now()));
    notifyListeners();
  }

  void _onSession() {
    final id = _userId();
    if (id == _owner) return;
    _owner = id;
    _walletBalance = null;
    _earned = null;
    _pending = 0;
    _summary = null;
    _summaryFailed = false;
    _pendingRows = const [];
    _readAt = null;
    _expected.clear();
    notifyListeners();
  }

  /// Puanı yeniden okur. Süren okuma varsa ona katılır (aynı anda açılan sayfalar istek çoğaltmaz). Okunamayan parça
  /// eski değerini korur (hata ya da ağ yokken sayı kaybolmaz).
  Future<BuanPointsRead> refresh() => _inFlight ??= _read().whenComplete(() => _inFlight = null);

  /// Son okuma [maxAge]'den eskiyse yeniler (sayfa açılışı); değilse eldeki değer yeter.
  Future<void> refreshIfStale({Duration maxAge = const Duration(minutes: 1)}) async {
    final at = _readAt;
    if (at != null && DateTime.now().difference(at) < maxAge) return;
    await refresh();
  }

  Future<BuanPointsRead> _read() async {
    final owner = _owner;
    // Misafirin puanı yok: ağa çıkılmaz, cüzdan "yok" sayılır (BU'AN ekranı hataya düşmez).
    if (_session != null && owner == null) {
      return (wallet: const Failure<BuanWallet>(UnavailableException()), marketOpen: false, earned: null);
    }
    final before = _serverTotal;
    // Özet (tek kaynak) ve `puanlarim` (yüklenmemiş satırların ayrıntısı) cüzdanla aynı anda. Canlıda cüzdan ucu yok
    // (ağa çıkmadan döner): pazar durumu da aynı turda; özet ucu yoksa harcanabilir bakiye `hediye-bakiyem`'den.
    final pointsF = _repo.points();
    final summaryF = _repo.summary();
    final wallet = await _repo.wallet();
    final summaryRead = await summaryF;
    final summary = summaryRead.dataOrNull;
    var marketOpen = false;
    final live = switch (wallet) {
      Failure(error: UnavailableException()) => true,
      _ => false,
    };
    if (live) {
      marketOpen = summary != null
          ? await _repo.giftMarketEnabled()
          : (await (_repo.giftMarketEnabled(), _repo.loadGiftBalance()).wait).$1;
    }
    final points = await pointsF;
    final fresh = switch (points) {
      Success(:final data, :final fromCache) when !fromCache => data,
      _ => null,
    };
    final earned = live ? summary?.totalEarned ?? points.dataOrNull?.earned : null;
    final pending = summary?.pendingApproval ?? wallet.dataOrNull?.pending ?? fresh?.pending;
    if (owner == _owner) {
      if (summary != null) {
        _summary = summary;
        _summaryFailed = false;
      } else if (summaryRead case Failure(:final error)) {
        // Uç yok (eski sunucu) ya da misafir: kutu çizilmez, eski türetme; başka hata: "şu an alınamadı".
        _summaryFailed = error is! UnavailableException && error is! UnauthorizedException;
      }
      if (wallet.dataOrNull case final w?) _walletBalance = w.balance;
      if (earned != null) _earned = earned;
      if (pending != null) _pending = pending;
      if (fresh != null) _pendingRows = _rowsOf(fresh);
      final now = _readAt = DateTime.now();
      // Sunucu toplamı ne kadar arttıysa o kadar önizleme düşer (en eskiden); süresi dolanlar da.
      if ((before, _serverTotal) case (final int b, final int a)) {
        var grown = a - b;
        while (_expected.isNotEmpty && grown >= _expected.first.amount) {
          grown -= _expected.removeAt(0).amount;
        }
      }
      _expected.removeWhere((e) => now.difference(e.at) > _expectFor);
      notifyListeners();
    }
    return (wallet: wallet, marketOpen: marketOpen, earned: earned);
  }

  static List<BuanPendingItem> _rowsOf(PointsPage page) => [
    for (final t in page.items)
      if (!t.forChild && (t.status == BuanTxStatus.queued || t.status == BuanTxStatus.pending))
        BuanPendingItem(title: t.title, amount: t.amount, needsApproval: t.status == BuanTxStatus.pending),
  ];

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    _repo.balance.removeListener(notifyListeners);
    _auto?.dispose();
    super.dispose();
  }

  _AutoSync? _auto;

  /// Uygulama açıkken puanı kendiliğinden tazeler (yalnız uygulamada; testte çağrılmaz):
  /// - bir görev ilerleyince ~75 sn sonra bir kez daha (sunucu olayı dakikada bir işler; anket, merkeze geliş gibi
  ///   olay görevlerinin puanı ilk okumada henüz görünmez),
  /// - yolda puan varken 5 dakikada bir (puan hesaba yazılınca uyarı kalkar, sayılar her sayfada eşitlenir),
  /// - uygulama öne gelince (son okuma 1 dakikadan eskiyse).
  void startAutoSync() => _auto ??= _AutoSync(this);
}

class _AutoSync with WidgetsBindingObserver {
  _AutoSync(this._store) {
    BuanTaskEvents.changes.addListener(_onTask);
    _store.addListener(_schedulePoll);
    WidgetsBinding.instance.addObserver(this);
  }

  final BuanPointsStore _store;
  Timer? _afterTask;
  Timer? _poll;
  bool _foreground = true;

  static const afterTask = Duration(seconds: 75);
  static const pollEvery = Duration(minutes: 5);

  void _onTask() {
    _afterTask?.cancel();
    _afterTask = Timer(afterTask, () => unawaited(_store.refresh()));
  }

  void _schedulePoll() {
    if (_store.pending <= 0 || !_foreground) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    _poll ??= Timer(pollEvery, () {
      _poll = null;
      unawaited(_store.refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_store.refreshIfStale());
    _schedulePoll();
  }

  void dispose() {
    BuanTaskEvents.changes.removeListener(_onTask);
    _store.removeListener(_schedulePoll);
    WidgetsBinding.instance.removeObserver(this);
    _afterTask?.cancel();
    _poll?.cancel();
  }
}

import 'dart:async';
import 'dart:math';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/models/profile/child_access.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../gift_wallet_codes.dart';
import 'gift_goal_store.dart';

/// E3 · Ödül detayı + takas.
///
/// Idempotency: anahtar kesin bir sunucu yanıtına dek (başarı ya da kesin red) korunur. Belirsiz hatadan
/// (ağ, zaman aşımı, 5xx: sipariş sunucuda oluşmuş olabilir) sonra sheet kapatılıp yeniden açılsa da AYNI
/// anahtar gönderilir; böylece sunucu çift düşüm yapmaz.
///
/// "Kimin puanıyla?" (site `BuanHediyeAlDialog`): yetişkin oturumunda `hediye-cuzdanlarim` okunur; seçilebilir çocuk
/// cüzdanı varsa veli kendi puanı (varsayılan) yerine çocuğunun puanını seçebilir. Cüzdan değişince anahtar silinir
/// (aynı anahtar başka cüzdanla 409 `hediye.idempotency_catisiyor`). Çocuk oturumunda ([childAccess]) uç hiç istenmez,
/// seçim gösterilmez.
class RewardDetailViewModel extends LoadableViewModel<BuanReward> {
  /// [goals] yoksa (eski testler) "Hedefim yap" düğmesi ve hedef satırı çizilmez.
  RewardDetailViewModel(this._repo, this.rewardId, {String Function()? keyFactory, ChildAccess Function()? childAccess, this.goals})
    : _newKey = keyFactory ?? uuidV4,
      _childAccess = childAccess ?? (() => ChildAccess.adult) {
    _repo.balance.addListener(notify);
    goals?.addListener(notify);
  }

  final BuanRepository _repo;
  final String rewardId;
  final String Function() _newKey;
  final ChildAccess Function() _childAccess;

  GiftWallets _wallets = GiftWallets.none;
  String? _childId;

  /// Seçilebilir çocuk cüzdanları; boşsa seçim gösterilmez (özellik kapalı, çocuk yok, çocuk oturumu, uç okunamadı).
  List<GiftChildWallet> get childWallets => _wallets.selectable;

  /// Seçili çocuk cüzdanı; null: kendi puanı (varsayılan).
  GiftChildWallet? get selectedChild {
    final id = _childId;
    if (id == null) return null;
    for (final c in childWallets) {
      if (c.childId == id) return c;
    }
    return null;
  }

  /// Seçili cüzdanın harcanabilir BU'AN'ı; çocuk cüzdanında bilinmiyorsa null.
  int? get spendable => selectedChild == null ? balance : selectedChild!.spendable;

  /// Cüzdan seç (null: kendi puanı). Önceki anahtar başka gövdeye aitti: yeni akış, hata silinir.
  void selectWallet(String? childId) {
    if (_redeeming || childId == _childId) return;
    if (childId != null && !childWallets.any((c) => c.childId == childId)) return;
    _childId = childId;
    _idempotencyKey = null;
    _redeemError = null;
    notify();
  }

  /// Yetişkinde cüzdanlar okunur; okunamazsa seçim yok (site `.catch(() => null)`), çocukta hiç istenmez.
  Future<void> _loadWallets() async {
    if (_childAccess().isChild) {
      _setWallets(GiftWallets.none);
      return;
    }
    final r = await _repo.giftWallets();
    if (isDisposed) return;
    _setWallets(r.dataOrNull ?? GiftWallets.none);
  }

  void _setWallets(GiftWallets next) {
    _wallets = next;
    // Seçili çocuk artık listede değilse kendi puanına dönülür (yeni anahtarla).
    if (_childId != null && selectedChild == null) {
      _childId = null;
      _idempotencyKey = null;
    }
  }

  final GiftGoalStore? goals;
  int? _pace;

  String? _idempotencyKey;
  bool _redeeming = false;
  AppException? _redeemError;
  BuanRedeemResult? _result;
  int? _balanceBefore;

  int get balance => _repo.balance.value ?? 0;

  /// Kendi hediye bakiyesi okundu mu (okunmadıysa seçimde "Bakiye okunamadı").
  bool get hasBalance => _repo.balance.value != null;
  BuanReward? get reward => state.dataOrNull;

  /// Seçili cüzdanda takastan sonra kalacak (çocuk cüzdanı bilinmiyorsa fiyatın eksisi).
  int get balanceAfter => (spendable ?? 0) - (reward?.price ?? 0);

  /// Katalogdaki uygunluk velinin bakiyesine göredir: çocuk cüzdanında yalnız stok ve limit engeli geçerli, bakiye
  /// çocuğun harcanabilir BU'AN'ıyla karşılaştırılır (site `cocukCuzdaniylaAlinabilirMi`; son karar sunucuda).
  bool get canAfford {
    final r = reward;
    if (r == null) return false;
    if (selectedChild case final c?) {
      final reason = r.blockReason;
      if (reason != null && reason != 'yetersiz_bakiye') return false;
      return c.spendable != null && c.spendable! >= r.price;
    }
    return r.price <= balance;
  }

  int get missing => max(0, (reward?.price ?? 0) - (spendable ?? 0));
  bool get soldOut => reward?.soldOut ?? false;
  bool get limitReached => reward?.limitReached ?? false;

  /// Bakiyeye göre ilerleme (karttaki yüzdeyle aynı).
  int get percent => GiftGoalStore.percent(balance, reward?.price ?? 0);

  /// Bu hediye kişinin seçtiği hedef mi?
  bool get isGoal => goals?.goalId == rewardId;

  /// "Hedefim yap" gösterilir mi: bakiye yetmiyor, hediye alınabilir durumda.
  bool get canMakeGoal => goals != null && reward != null && !canAfford && !soldOut && !limitReached;

  Future<void> makeGoal() async => goals?.setGoal(rewardId);

  /// "Bu hızla yaklaşık N gün"; hız bilinmiyorsa null.
  int? get daysToGoal => GiftGoalStore.daysTo(missing, _pace);

  /// Kargo teslimli hediyede adres zorunlu; yalnız bellekte tutulur.
  bool get needsAddress => reward?.delivery == GiftDelivery.cargo;
  GiftAddress? _address;
  GiftAddress? get address => _address;
  void setAddress(GiftAddress? a) {
    _address = a;
    notify();
  }

  /// Takas başlatılabilir mi (adres, kargo hediyesinde sheet'ten önce sorulur).
  bool get canStart => reward != null && canAfford && !soldOut && !limitReached;
  bool get canRedeem => canStart && (!needsAddress || (_address?.isComplete ?? false));

  bool get redeeming => _redeeming;
  AppException? get redeemError => _redeemError;
  BuanRedeemResult? get result => _result;

  /// Takas öncesi / sonrası bakiye (başarı ekranında 600 ms sayım); çocuk cüzdanıyla alımda çocuğunki.
  int get balanceBefore => _balanceBefore ?? spendable ?? 0;

  /// Başarıdan sonra düşülen cüzdanda kalan: çocuk cüzdanında `kalanBakiye`, kendi puanında paylaşılan bakiye.
  int get balanceAfterRedeem => _paidBy == null ? balance : (_result?.balance ?? max(0, balanceBefore - (reward?.price ?? 0)));

  /// Başarılı alımın düşüldüğü çocuk cüzdanı; null: kendi puanı.
  GiftChildWallet? get paidBy => _paidBy;
  GiftChildWallet? _paidBy;
  String? get idempotencyKey => _idempotencyKey;

  /// Bakiye her açılışta ve yenilemede okunur: sonradan kazanılan puan (ya da başka cihazdaki takas) görünsün.
  @override
  Object? get memoKey => rewardId;

  @override
  Future<ApiResult<BuanReward>> fetch() async {
    unawaited(_loadPace());
    final reward = _repo.reward(rewardId);
    await (_repo.loadGiftBalance(), _loadWallets()).wait;
    return reward;
  }

  Future<void> _loadPace() async {
    final pace = await goals?.dailyPace();
    if (isDisposed || pace == _pace) return;
    _pace = pace;
    notify();
  }

  /// Onay sheet'i açılırken çağrılır. Belirsiz hatadan kalan anahtar varsa o yeniden kullanılır.
  void beginRedeem() {
    _idempotencyKey ??= _newKey();
    _redeemError = null;
    notify();
  }

  /// Sheet kapatıldı (Vazgeç). Anahtar silinmez: belirsiz hatadan sonra yeniden açılışta aynısı gider.
  void cancelRedeem() {
    if (_redeeming) return;
    _redeemError = null;
    notify();
  }

  /// İstek sunucuya ulaşıp işlenmiş olabilir mi (ağ, zaman aşımı, iptal, 5xx, okunamayan yanıt)?
  static bool _ambiguous(AppException e) => switch (e) {
    NetworkException() || CancelledException() || ParseException() => true,
    ServerException(:final statusCode) => statusCode == null || statusCode >= 500,
    _ => false,
  };

  /// true → başarılı; [result] dolar, paylaşılan bakiye güncellenir.
  Future<bool> redeem() async {
    final r = reward;
    if (r == null || _redeeming || !canRedeem) return false;
    final key = _idempotencyKey ??= _newKey();
    final child = selectedChild;
    final before = spendable ?? 0;
    _redeeming = true;
    _redeemError = null;
    notify();
    final res = await _repo.redeem(r, idempotencyKey: key, address: needsAddress ? _address : null, childId: child?.childId);
    if (isDisposed) return false;
    _redeeming = false;
    switch (res) {
      case Success(:final data):
        _balanceBefore = before;
        _paidBy = child;
        _result = data;
        _idempotencyKey = null;
        _address = null;
        notify();
        // Çocuğun cüzdanı değişti (site: kapanınca `cuzdanlarim` tazelenir).
        if (child != null) unawaited(_refreshWallets());
        return true;
      case Failure(:final error):
        _redeemError = error;
        // Kesin redde sonraki deneme yeni anahtar alır; belirsiz hatada aynı anahtar korunur.
        if (!_ambiguous(error)) _idempotencyKey = null;
        // Çocuk cüzdanı kapandı: seçim gizlenir, kendi puanıyla devam edilir.
        if (child != null && error.code == GiftWalletCodes.closed) {
          _wallets = GiftWallets.none;
          _childId = null;
          _idempotencyKey = null;
        }
        notify();
        // Takas sunucuda gerçekleşmiş ya da bakiye değişmiş olabilir: güncel bakiye okunur.
        unawaited(_repo.loadGiftBalance());
        // Bağ kalktı, çocuk merkeze bağlı değil ya da bakiye değişti: liste tazelenir.
        if (child != null && error.code != GiftWalletCodes.closed) unawaited(_refreshWallets());
        return false;
    }
  }

  Future<void> _refreshWallets() async {
    await _loadWallets();
    if (!isDisposed) notify();
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    goals?.removeListener(notify);
    super.dispose();
  }
}

import 'dart:async';
import 'dart:math';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';

/// E3 · Ödül detayı + takas.
///
/// Idempotency: anahtar kesin bir sunucu yanıtına dek (başarı ya da kesin red) korunur. Belirsiz hatadan
/// (ağ, zaman aşımı, 5xx: sipariş sunucuda oluşmuş olabilir) sonra sheet kapatılıp yeniden açılsa da AYNI
/// anahtar gönderilir; böylece sunucu çift düşüm yapmaz.
class RewardDetailViewModel extends LoadableViewModel<BuanReward> {
  RewardDetailViewModel(this._repo, this.rewardId, {String Function()? keyFactory}) : _newKey = keyFactory ?? uuidV4 {
    _repo.balance.addListener(notify);
  }

  final BuanRepository _repo;
  final String rewardId;
  final String Function() _newKey;

  String? _idempotencyKey;
  bool _redeeming = false;
  AppException? _redeemError;
  BuanRedeemResult? _result;
  int? _balanceBefore;

  int get balance => _repo.balance.value ?? 0;
  BuanReward? get reward => state.dataOrNull;
  int get balanceAfter => balance - (reward?.price ?? 0);
  bool get canAfford => reward != null && reward!.price <= balance;
  int get missing => max(0, (reward?.price ?? 0) - balance);
  bool get soldOut => reward?.soldOut ?? false;
  bool get limitReached => reward?.limitReached ?? false;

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

  /// Takas öncesi / sonrası bakiye (başarı ekranında 600 ms sayım).
  int get balanceBefore => _balanceBefore ?? balance;
  String? get idempotencyKey => _idempotencyKey;

  /// Bakiye her açılışta ve yenilemede okunur: sonradan kazanılan puan (ya da başka cihazdaki takas) görünsün.
  @override
  Object? get memoKey => rewardId;

  @override
  Future<ApiResult<BuanReward>> fetch() async {
    final reward = _repo.reward(rewardId);
    await _repo.loadGiftBalance();
    return reward;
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
    final before = balance;
    _redeeming = true;
    _redeemError = null;
    notify();
    final res = await _repo.redeem(r, idempotencyKey: key, address: needsAddress ? _address : null);
    if (isDisposed) return false;
    _redeeming = false;
    switch (res) {
      case Success(:final data):
        _balanceBefore = before;
        _result = data;
        _idempotencyKey = null;
        _address = null;
        notify();
        return true;
      case Failure(:final error):
        _redeemError = error;
        // Kesin redde sonraki deneme yeni anahtar alır; belirsiz hatada aynı anahtar korunur.
        if (!_ambiguous(error)) _idempotencyKey = null;
        notify();
        // Takas sunucuda gerçekleşmiş ya da bakiye değişmiş olabilir: güncel bakiye okunur.
        unawaited(_repo.loadGiftBalance());
        return false;
    }
  }

  @override
  void dispose() {
    _repo.balance.removeListener(notify);
    super.dispose();
  }
}

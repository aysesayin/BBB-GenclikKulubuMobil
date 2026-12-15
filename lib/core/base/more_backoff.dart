import '../network/api_result.dart';

/// Sonsuz kaydırmalı listede sonraki sayfa isteğinin kısa beklemesi. Sayfa alınamazsa (çoğu kez çevrimdışı) liste
/// sonundaki her kaydırma karesi yeniden `loadMore` çağırır; bekleme olmasa her kare art arda istek atar ve liste her
/// yanıtta iki kez yeniden kurulurdu. [wait] dolunca kaydırma yeniden dener (bağlantı gelince kendiliğinden toparlanır);
/// yenileme ([reset]) ve başarılı sayfa beklemeyi kaldırır.
class MoreBackoff {
  MoreBackoff({this.wait = defaultWait, DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const defaultWait = Duration(seconds: 5);

  final Duration wait;
  final DateTime Function() _now;
  DateTime? _failedAt;

  /// Son sayfa isteği başarısız oldu ve [wait] dolmadı: `loadMore` istek atmadan dönmeli.
  bool get blocked => switch (_failedAt) {
    final at? => _now().difference(at) < wait,
    null => false,
  };

  /// Sayfa isteğinin sonucunu kaydeder.
  void record(ApiResult<Object?> result) => _failedAt = result is Failure ? _now() : null;

  /// Liste yenilendi / süzgeç değişti.
  void reset() => _failedAt = null;
}

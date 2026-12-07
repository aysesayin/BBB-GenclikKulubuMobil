import 'package:flutter/foundation.dart';

/// Hediye pazarı açık mı (canlı `hediye-pazari` `etkin`; 503 `hediye.kapali` da kapatır). Kapalıyken Pazar ve
/// Hediyelerim rotaları yönlendirilir, giriş butonları gizlenir.
abstract final class GiftMarketFlag {
  static final enabled = ValueNotifier<bool>(false);
}

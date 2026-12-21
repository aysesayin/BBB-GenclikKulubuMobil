import 'package:flutter/foundation.dart';

import '../auth/auth_session.dart';

/// Çocuk profili aydınlatma metni (`GET onay-metinleri/cocuk-profili`; sözleşme `mobil-cocuk-profili.md` §3.1). Metin
/// panelden yayımlanır, uygulama yazmaz (karar 0048); veli cihaz bağlarken okur ve beyanla onaylar.
@immutable
class ChildConsentText {
  const ChildConsentText({required this.id, required this.version, required this.title, required this.body, this.publishedAt});

  /// `onayMetniId` olarak geri gönderilir.
  final String id;
  final int version;
  final String title, body;
  final DateTime? publishedAt;

  @override
  bool operator ==(Object other) =>
      other is ChildConsentText && other.id == id && other.version == version && other.title == title && other.body == body;

  @override
  int get hashCode => Object.hash(id, version, title, body);
}

/// Velinin ürettiği bağlama kodu (`POST cocuklar/{id}/baglama-kodu`): 6 hane, 5 dakika, tek kullanım. [qrPayload]
/// `gkcocuk:1:{baglamaId}:{kod}` olarak QR'a basılır.
@immutable
class ChildLinkCode {
  const ChildLinkCode({required this.code, required this.linkId, required this.qrPayload, required this.expiresAt});

  final String code, linkId, qrPayload;

  /// UTC.
  final DateTime expiresAt;
}

/// Bağlama ya da atama yanıtı (`TokenYaniti`). [user] yalnız mock fixture'ında gelir (canlıda profil ayrıca okunur).
@immutable
class ChildSessionTokens {
  const ChildSessionTokens({
    required this.accessToken,
    required this.refreshToken,
    this.accessExpiry,
    this.sessionId,
    this.user,
  });

  final String accessToken, refreshToken;
  final DateTime? accessExpiry;
  final String? sessionId;
  final AuthUser? user;
}

/// Çocuğun bağlı cihazı (409 `cocuk.cihaz_siniri` ekindeki `cihazlar` satırı; §6.1).
@immutable
class ChildLinkedDevice {
  const ChildLinkedDevice({this.sessionId = '', this.deviceType = '', this.deviceName, this.linkPath, this.linkedAt, this.lastUsed});

  final String sessionId, deviceType;
  final String? deviceName, linkPath;
  final DateTime? linkedAt, lastUsed;

  /// Sözleşme §6.1: son kullanım 7 günden eskiyse "Uzun süredir kullanılmıyor" (uygulama silinmiş olabilir).
  static const staleAfter = Duration(days: 7);

  bool isStale(DateTime now) {
    final last = lastUsed;
    return last != null && now.difference(last) > staleAfter;
  }
}

/// Cihaz sınırı dolu (409 `cocuk.cihaz_siniri`): sınır ve bağlı cihazlar.
@immutable
class ChildDeviceLimit {
  const ChildDeviceLimit({this.limit, this.devices = const []});

  final int? limit;
  final List<ChildLinkedDevice> devices;
}

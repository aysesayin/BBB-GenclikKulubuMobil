import 'package:flutter/foundation.dart';

/// "Velimden iste" isteğinin durumu (`CikisIstegiDto.durum`). Sunucu adı [wire].
enum ChildSignOutRequestStatus {
  /// Veli henüz onaylamadı; ekran yoklamayı sürdürür.
  pending('BEKLIYOR'),

  /// Veli onayladı: sunucu oturumu kapattı, yerel oturum silinir.
  approved('ONAYLANDI'),

  /// 10 dakika doldu: yeni istek gerekir.
  expired('SURESI_DOLDU');

  const ChildSignOutRequestStatus(this.wire);

  final String wire;

  /// Bilinmeyen durum bekliyor sayılır (yeni sunucunun eklediği ara durum ekranı bozmaz; yoklama sürer).
  static ChildSignOutRequestStatus parse(Object? wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return pending;
  }
}

/// Çocuğun çıkış isteği (`POST cocuk-oturumu/cikis-istegi`, `GET …/{istekId}`; sözleşme `mobil-cocuk-profili.md` §5.2).
/// Aynı cihaz yeniden isterse sunucu aynı isteği döner.
@immutable
class ChildSignOutRequest {
  const ChildSignOutRequest({required this.id, required this.status, required this.expiresAt});

  /// `istekId`.
  final String id;

  /// `durum`.
  final ChildSignOutRequestStatus status;

  /// `sonGecerlilik` (UTC).
  final DateTime expiresAt;

  @override
  bool operator ==(Object other) =>
      other is ChildSignOutRequest && other.id == id && other.status == status && other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(id, status, expiresAt);

  @override
  String toString() => 'ChildSignOutRequest($id, ${status.wire}, $expiresAt)';
}

import 'package:flutter/foundation.dart';

import 'child_access.dart';
import 'child_link.dart';

/// Velinin çocuk yönetimi (sözleşme `mobil-cocuk-profili.md` §6; veli token'ı). Alanlar sunucunun döndürdüğüdür:
/// gelmeyen alan null kalır ve ekranda çizilmez (karar 0048).

/// İzin satırı (`CocukIzniDto {izin, acik, veliAyari, kurumAcik, varsayilan}`).
@immutable
class ChildPermissionSetting {
  const ChildPermissionSetting({
    required this.permission,
    required this.enabled,
    this.parentSetting,
    this.institutionAllows = true,
    this.byDefault = false,
  });

  final ChildPermission permission;

  /// `acik`: sonuç (veli ayarı ∧ kurum sınırı); anahtar bunu gösterir.
  final bool enabled;

  /// `veliAyari`: velinin seçimi; null = kurum varsayılanı.
  final bool? parentSetting;

  /// `kurumAcik`: false → kurum kapattı, veli açamaz (anahtar pasif).
  final bool institutionAllows;

  /// `varsayilan`: kurum varsayılanı.
  final bool byDefault;

  ChildPermissionSetting withValue(bool value) => ChildPermissionSetting(
    permission: permission,
    enabled: value && institutionAllows,
    parentSetting: value,
    institutionAllows: institutionAllows,
    byDefault: byDefault,
  );

  @override
  bool operator ==(Object other) =>
      other is ChildPermissionSetting &&
      other.permission == permission &&
      other.enabled == enabled &&
      other.parentSetting == parentSetting &&
      other.institutionAllows == institutionAllows &&
      other.byDefault == byDefault;

  @override
  int get hashCode => Object.hash(permission, enabled, parentSetting, institutionAllows, byDefault);
}

/// Çocuğun erişim ayarı (`GET/PUT cocuklar/{id}/erisim` → `CocukErisimDto`). İzin ve PIN iki veli için ortaktır.
@immutable
class ChildPermissionSettings {
  const ChildPermissionSettings({
    this.permissions = const [],
    this.pinSet = false,
    this.deviceLimit,
    this.lastChangedBy,
    this.lastChangedAt,
  });

  /// Tanınan izinler, [ChildPermission] sırasıyla (bilinmeyen izin adı atlanır).
  final List<ChildPermissionSetting> permissions;

  /// `pinTanimli`.
  final bool pinSet;

  /// `cihazSiniri`.
  final int? deviceLimit;

  /// `sonDegistirenVeliId`; kimse değiştirmediyse null.
  final String? lastChangedBy;

  /// `sonDegisiklikAni` (UTC).
  final DateTime? lastChangedAt;

  ChildPermissionSetting? of(ChildPermission p) {
    for (final s in permissions) {
      if (s.permission == p) return s;
    }
    return null;
  }

  /// [setting] satırını değiştirir (yoksa olduğu gibi).
  ChildPermissionSettings replace(ChildPermissionSetting setting) => copyWith(
    permissions: [for (final s in permissions) s.permission == setting.permission ? setting : s],
  );

  ChildPermissionSettings copyWith({List<ChildPermissionSetting>? permissions, bool? pinSet}) => ChildPermissionSettings(
    permissions: permissions ?? this.permissions,
    pinSet: pinSet ?? this.pinSet,
    deviceLimit: deviceLimit,
    lastChangedBy: lastChangedBy,
    lastChangedAt: lastChangedAt,
  );
}

/// Çocuğun BU'AN özeti (`CocukBuanOzetDto {toplamKazanim, seviyeAdi, hediyeSayisi}`).
@immutable
class ChildBuanSummary {
  const ChildBuanSummary({this.totalEarned, this.levelName, this.giftCount});

  final int? totalEarned;

  /// Boş ad null.
  final String? levelName;
  final int? giftCount;
}

/// Çocuğun son fırsat talebi (`CocukFirsatDto {firsatBasligi, isOrtagiAdi, talepAni}`).
@immutable
class ChildOpportunityClaim {
  const ChildOpportunityClaim({required this.title, this.partnerName, this.claimedAt});

  final String title;
  final String? partnerName;
  final DateTime? claimedAt;
}

/// Velinin çocuk özeti (`GET cocuklar/{id}/ozet` → `CocukOzetiDto`).
@immutable
class ChildSummary {
  const ChildSummary({
    required this.id,
    this.name,
    this.age,
    this.lastLogin,
    this.devices,
    this.deviceLimit,
    this.access,
    this.buan,
    this.recentOpportunities = const [],
    this.openApplications,
    this.pendingSignOutRequests = 0,
  });

  /// `cocukProfilId`.
  final String id;
  final String? name;
  final int? age;
  final DateTime? lastLogin;

  /// `cihazlar` (açık oturumlar); alan gelmediyse null.
  final List<ChildLinkedDevice>? devices;

  /// `cihazSiniri`.
  final int? deviceLimit;
  final ChildPermissionSettings? access;
  final ChildBuanSummary? buan;
  final List<ChildOpportunityClaim> recentOpportunities;

  /// `acikBasvuruSayisi`.
  final int? openApplications;

  /// `bekleyenCikisIstegi`: bekleyen çıkış isteği sayısı.
  final int pendingSignOutRequests;

  ChildSummary copyWith({List<ChildLinkedDevice>? devices, ChildPermissionSettings? access, int? pendingSignOutRequests}) =>
      ChildSummary(
        id: id,
        name: name,
        age: age,
        lastLogin: lastLogin,
        devices: devices ?? this.devices,
        deviceLimit: deviceLimit,
        access: access ?? this.access,
        buan: buan,
        recentOpportunities: recentOpportunities,
        openApplications: openApplications,
        pendingSignOutRequests: pendingSignOutRequests ?? this.pendingSignOutRequests,
      );
}

/// Velinin gördüğü bekleyen çıkış isteği (`GET cocuklar/{id}/cikis-istekleri` → `CikisIstegiVeliDto`). [code] çocuğa
/// söylenecek 6 hanedir; çocuk cihazına yazarsa da çıkış olur.
@immutable
class ChildPendingSignOut {
  const ChildPendingSignOut({
    required this.id,
    required this.code,
    required this.expiresAt,
    this.sessionId,
    this.deviceName,
    this.createdAt,
  });

  /// `istekId`.
  final String id;

  /// `kod`.
  final String code;

  /// `sonGecerlilik` (UTC).
  final DateTime expiresAt;
  final String? sessionId, deviceName;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) =>
      other is ChildPendingSignOut &&
      other.id == id &&
      other.code == code &&
      other.expiresAt == expiresAt &&
      other.sessionId == sessionId &&
      other.deviceName == deviceName;

  @override
  int get hashCode => Object.hash(id, code, expiresAt, sessionId, deviceName);
}

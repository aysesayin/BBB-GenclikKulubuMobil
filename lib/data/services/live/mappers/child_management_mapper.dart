import '../../../models/profile/child_access.dart';
import '../../../models/profile/child_link.dart';
import '../../../models/profile/child_management.dart';
import 'child_link_mapper.dart';

/// Velinin çocuk yönetimi yanıtları (sözleşme `mobil-cocuk-profili.md` §6). Canlı ve mock aynı alan adlarını taşır.
/// Gelmeyen alan null kalır; bozuk liste satırı atlanır (ekranın geri kalanı çizilir).
abstract final class ChildManagementMapper {
  static String? _str(Object? v) {
    final s = v is String ? v.trim() : (v == null ? '' : '$v');
    return s.isEmpty ? null : s;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;

  /// Satırları okur; okunamayan satır atlanır.
  static List<T> _rows<T>(Object? raw, T Function(Map<String, dynamic> j) f) {
    final source = raw is Map ? (raw['items'] ?? raw['kayitlar']) : raw;
    if (source is! List) return const [];
    final out = <T>[];
    for (final row in source.whereType<Map<dynamic, dynamic>>()) {
      try {
        out.add(f(row.cast<String, dynamic>()));
      } on Object {
        // satır okunamadı
      }
    }
    return out;
  }

  /// `GET cocuklar/{id}/oturumlar` → `CocukCihaziDto[]`.
  static List<ChildLinkedDevice> devices(Object? data) => _rows(data, ChildLinkMapper.device);

  /// `CocukIzniDto`; bilinmeyen izin adı [FormatException] (listeden atlanır).
  static ChildPermissionSetting permission(Map<String, dynamic> j) {
    final p = ChildPermission.parse(j['izin']);
    if (p == null) throw const FormatException('bilinmeyen izin');
    final kurum = j['kurumAcik'];
    final veli = j['veliAyari'];
    return ChildPermissionSetting(
      permission: p,
      enabled: j['acik'] == true,
      parentSetting: veli is bool ? veli : null,
      // Alan yoksa kurum sınırı bilinmiyor: veli yine dener, son karar sunucuda.
      institutionAllows: kurum is bool ? kurum : true,
      byDefault: j['varsayilan'] == true,
    );
  }

  /// `CocukErisimDto {izinler, pinTanimli, cihazSiniri, sonDegistirenVeliId, sonDegisiklikAni}`.
  static ChildPermissionSettings access(Map<String, dynamic> j) {
    final list = [..._rows(j['izinler'], permission)]..sort((a, b) => a.permission.index.compareTo(b.permission.index));
    // Aynı izin iki kez gelirse ilki.
    final seen = <ChildPermission>{};
    return ChildPermissionSettings(
      permissions: [for (final s in list) if (seen.add(s.permission)) s],
      pinSet: j['pinTanimli'] == true,
      deviceLimit: _int(j['cihazSiniri']),
      lastChangedBy: _str(j['sonDegistirenVeliId']),
      lastChangedAt: _date(j['sonDegisiklikAni']),
    );
  }

  /// `CocukFirsatDto`; başlıksız satır atlanır.
  static ChildOpportunityClaim opportunity(Map<String, dynamic> j) {
    final title = _str(j['firsatBasligi']);
    if (title == null) throw const FormatException('fırsat başlığı yok');
    return ChildOpportunityClaim(title: title, partnerName: _str(j['isOrtagiAdi']), claimedAt: _date(j['talepAni']));
  }

  /// `CocukOzetiDto`. Kimlik yoksa [FormatException].
  static ChildSummary summary(Map<String, dynamic> j) {
    final id = _str(j['cocukProfilId']);
    if (id == null) throw const FormatException('cocukProfilId yok');
    final erisim = j['erisim'];
    final buan = j['buan'];
    return ChildSummary(
      id: id,
      name: _str(j['ad']),
      age: _int(j['yas']),
      lastLogin: _date(j['sonGiris']),
      devices: j['cihazlar'] is List ? devices(j['cihazlar']) : null,
      deviceLimit: _int(j['cihazSiniri']),
      access: erisim is Map ? access(erisim.cast<String, dynamic>()) : null,
      buan: buan is Map
          ? ChildBuanSummary(
              totalEarned: _int(buan['toplamKazanim']),
              levelName: _str(buan['seviyeAdi']),
              giftCount: _int(buan['hediyeSayisi']),
            )
          : null,
      recentOpportunities: _rows(j['sonFirsatlar'], opportunity),
      openApplications: _int(j['acikBasvuruSayisi']),
      pendingSignOutRequests: _int(j['bekleyenCikisIstegi']) ?? 0,
    );
  }

  /// `CikisIstegiVeliDto {istekId, oturumId, cihazAdi, kod, olusturmaAni, sonGecerlilik}`; kimlik, kod ya da süre
  /// yoksa [FormatException] (listeden atlanır: onaylanamaz ya da söylenemez).
  static ChildPendingSignOut signOutRequest(Map<String, dynamic> j) {
    final id = _str(j['istekId']), code = _str(j['kod']), expires = _date(j['sonGecerlilik']);
    if (id == null || code == null || expires == null) throw const FormatException('çıkış isteği eksik');
    return ChildPendingSignOut(
      id: id,
      code: code,
      expiresAt: expires,
      sessionId: _str(j['oturumId']),
      deviceName: _str(j['cihazAdi']),
      createdAt: _date(j['olusturmaAni']),
    );
  }

  static List<ChildPendingSignOut> signOutRequests(Object? data) => _rows(data, signOutRequest);
}

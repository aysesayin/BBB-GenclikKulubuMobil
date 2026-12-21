import '../../../models/profile/child_access.dart';
import '../../../models/profile/child_sign_out.dart';

/// `ProfilErisimDto` (`GET profil/erisim`) → [ChildAccess]. Mock fixture'ı da aynı şekli taşır (sözleşme alan adları).
///
/// - `profil` yalnız `COCUK` ise çocuk; başka her değer ya da alan yoksa yetişkin.
/// - Yetişkinde izinler okunmaz, dördü de açıktır (yetişkin hiçbir zaman engellenmez).
/// - Çocukta `izinler` yoksa hiçbir bölüm açık değildir (sunucunun varsayılan kapalı kuralı); bilinmeyen izin adı yok
///   sayılır.
abstract final class ChildAccessMapper {
  static const childProfile = 'COCUK';

  static ChildAccess fromJson(Map<String, dynamic> j) {
    if (j['profil'] != childProfile) return ChildAccess.adult;
    final raw = j['izinler'];
    return ChildAccess(
      isChild: true,
      permissions: {
        if (raw is List)
          for (final p in raw.map(ChildPermission.parse))
            ?p,
      },
      linkPath: ChildLinkPath.parse(j['baglamaYolu']),
      logoutApprovalRequired: j['cikisOnayiGerekli'] == true,
      pinSet: j['pinTanimli'] == true,
      ageGroup: ChildAgeGroup.parse(j['yasGrubu']),
      // Alan yoksa (eski API) bağlı say: "Velini davet et" yalnız açık `false`'ta görünür (site ile aynı).
      parentLinked: j['veliBagli'] != false,
    );
  }

  /// [fromJson]'un tersi (sözleşme alan adları): son bilinen erişim önbelleğe bununla yazılır, aynı eşleyiciyle okunur.
  static Map<String, dynamic> toJson(ChildAccess a) => {
    'profil': a.isChild ? childProfile : 'YETISKIN',
    'izinler': [for (final p in ChildPermission.values) if (a.permissions.contains(p)) p.wire],
    'baglamaYolu': ?a.linkPath?.wire,
    'cikisOnayiGerekli': a.logoutApprovalRequired,
    'pinTanimli': a.pinSet,
    'yasGrubu': ?a.ageGroup?.wire,
    'veliBagli': a.parentLinked,
  };
}

/// `CikisIstegiDto {istekId, durum, sonGecerlilik}` → [ChildSignOutRequest]. `sonGecerlilik` okunamazsa istek
/// geçersizdir ([FormatException]; çağıran `ParseException`'a çevirir).
abstract final class ChildSignOutMapper {
  static ChildSignOutRequest request(Map<String, dynamic> j) {
    final id = j['istekId'];
    final expires = DateTime.tryParse(j['sonGecerlilik'] as String? ?? '');
    if (id is! String || id.isEmpty || expires == null) throw const FormatException('CikisIstegiDto eksik');
    return ChildSignOutRequest(id: id, status: ChildSignOutRequestStatus.parse(j['durum']), expiresAt: expires.toUtc());
  }
}

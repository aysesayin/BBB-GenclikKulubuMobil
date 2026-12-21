import '../../core/router/routes.dart';
import '../../data/models/profile/child_access.dart';

/// Çocuk oturumunda bir yolun neden kapalı olduğu.
sealed class ChildBlock {
  const ChildBlock();
}

/// Veliye ait ekran (ödeme, başvuru, profil değişikliği, çocuk yönetimi…): sunucu 403 `cocuk.veli_gerekli` verir.
final class ChildParentOnly extends ChildBlock {
  const ChildParentOnly();
}

/// İzinle açılan bölüm kapalı: sunucu 403 `cocuk.izin_kapali` verir.
final class ChildPermissionOff extends ChildBlock {
  const ChildPermissionOff(this.permission);

  final ChildPermission permission;
}

/// Tablonun bir satırı: [prefix] ile başlayan yollar [permission] ister; [permission] null → yalnız veli.
/// [orPermission]: ekran iki bölümün işini görüyorsa (QR okut: tesis girişi BUAN, kasada fırsat FIRSAT) ikisinden biri
/// açıkken de açıktır; ikisi de kapalıysa [permission] kapalı sayılır.
class ChildRule {
  const ChildRule.parent(this.prefix) : permission = null, orPermission = null;
  const ChildRule.permission(this.prefix, ChildPermission this.permission) : orPermission = null;
  const ChildRule.eitherPermission(this.prefix, ChildPermission this.permission, ChildPermission this.orPermission);

  final String prefix;
  final ChildPermission? permission;
  final ChildPermission? orPermission;

  bool matches(String path) => path.startsWith(prefix);
}

/// Çocuk oturumunda hangi ekranın kapalı olduğu: **tek tablo** ([rules]). Menü satırları, Keşfet kısayolları, kartlar
/// ve sekmeler bununla gizlenir; doğrudan adresle (bildirim, bağlantı, `push`) gelinirse router "Bu işlemi velin
/// yapabilir" ekranına yönlendirir (`app_router` `_guard`).
///
/// Kaynak: backend `tests/Ortak/CocukErisimSiniflari.cs` (uç sınıfları) ve sözleşme `mobil-cocuk-profili.md` §2.
/// Ekran birden çok uca dayanıyorsa sınıfı, ekranın asıl işi belirler. Yetişkinde hiçbir satır uygulanmaz.
abstract final class ChildAccessPolicy {
  /// Sıra önemlidir: daha özel önek önce (ör. `/buan/pazar` HEDIYE, sonra `/buan` BUAN).
  static const rules = <ChildRule>[
    // Ödeme, sepet ve başvuru (`rezervasyon`, `odeme/*`, `kayitlarim/*` işlemleri YETISKIN).
    ChildRule.parent(Routes.purchase),
    ChildRule.parent(Routes.payment),
    ChildRule.parent('/basvuru/'),
    ChildRule.parent('/seans/'), // seans seçimi = satın alma akışının ilk adımı
    // Başvurularım listesi çocuğa açık (`kayitlarim`: yalnız kendi kayıtları, salt okunur, bilet QR'ı açık); kayıt
    // ayrıntısı (`basvuru`, `belgeler`, `onaylar`) ve iptal/ödeme işlemleri YETISKIN.
    ChildRule.parent('${Routes.applications}/'),
    // Profil değişikliği ve hesap işlemleri.
    ChildRule.parent(Routes.discounts),
    ChildRule.parent(Routes.children),
    ChildRule.parent(Routes.documents),
    ChildRule.parent(Routes.coupons),
    // Destek sayfası (SSS, yasal metinler: KVKK vb.) çocuğa açık; destek talebi formu, talepler ve hesap silme o
    // sayfada çocukta gizli. Talep ayrıntısı (`/profil/destek/{id}`) yalnız veli.
    ChildRule.parent('${Routes.support}/'),
    ChildRule.parent(Routes.surveys),
    ChildRule.parent(Routes.dues),
    ChildRule.parent(Routes.activeSessions),
    ChildRule.parent(Routes.consents),
    ChildRule.parent(Routes.qualifications),
    ChildRule.parent(Routes.myInterests),
    ChildRule.parent(Routes.deleteRequested),
    ChildRule.parent(Routes.firmPanel),
    ChildRule.parent(Routes.invite), // `buan/davet-baglantim` YETISKIN
    // Kayıt (ve davet bağlantısı `/davet/:code` → kayıt): çocuk oturumu açıkken başka hesap açmak veli işidir (site
    // `/kayit`, `/davet`).
    ChildRule.parent(Routes.register),
    // Hediye pazarı ve hediyelerim (HEDIYE); BU'AN'ın geri kalanı ve puanlar (BUAN).
    ChildRule.permission(Routes.market, ChildPermission.gift),
    ChildRule.permission(Routes.myGifts, ChildPermission.gift),
    ChildRule.permission(Routes.buan, ChildPermission.buan),
    ChildRule.permission(Routes.points, ChildPermission.buan),
    ChildRule.permission(Routes.pointMovements, ChildPermission.buan),
    // QR okut: tesis girişi (`tesis-girisi` BUAN) ve kasada fırsat (`firsatlar/okut` FIRSAT); ekran her dalı ayrıca
    // denetler (`QrScanViewModel`), firma daveti `/firma` ile zaten veliye ait.
    ChildRule.eitherPermission(Routes.qrScan, ChildPermission.buan, ChildPermission.opportunity),
    // Oyunlar (OYUN) ve fırsatlar (FIRSAT; `/firsat` hem `/firsatlar/**` hem `/firsat/{id}/**`).
    ChildRule.permission(Routes.games, ChildPermission.game),
    ChildRule.permission('/oyun/', ChildPermission.game), // tam ekran oyunlar (`GameRoutes`)
    ChildRule.permission('/firsat', ChildPermission.opportunity),
  ];

  /// [location] (yol, sorgu dahil olabilir) için kural; yoksa null.
  static ChildRule? ruleFor(String location) {
    final path = Uri.tryParse(location)?.path ?? location;
    for (final r in rules) {
      if (r.matches(path)) return r;
    }
    return null;
  }

  /// Bu erişimle [location] kapalı mı, neden? Yetişkinde ve açık bölümde null.
  static ChildBlock? blockOf(ChildAccess access, String location) {
    if (!access.isChild) return null;
    final rule = ruleFor(location);
    if (rule == null) return null;
    final permission = rule.permission;
    if (permission == null) return const ChildParentOnly();
    if (access.allows(permission)) return null;
    if (rule.orPermission case final other? when access.allows(other)) return null;
    return ChildPermissionOff(permission);
  }

  static bool blocks(ChildAccess access, String? location) => location != null && blockOf(access, location) != null;
}

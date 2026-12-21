import 'package:freezed_annotation/freezed_annotation.dart';

part 'child_access.freezed.dart';

/// Çocuk oturumunda veli/kurum izniyle açılan bölümler (`GET profil/erisim` → `izinler`). Sunucu adı [wire].
enum ChildPermission {
  game('OYUN'),
  buan('BUAN'),
  opportunity('FIRSAT'),
  gift('HEDIYE');

  const ChildPermission(this.wire);

  final String wire;

  /// Sunucu adı → izin; bilinmeyen ad null (yeni sunucunun eklediği bölüm uygulamayı bozmaz, yok sayılır).
  static ChildPermission? parse(Object? wire) {
    for (final p in values) {
      if (p.wire == wire) return p;
    }
    return null;
  }
}

/// Çocuk oturumunun açılış yolu (`baglamaYolu`); yetişkinde yok.
enum ChildLinkPath {
  /// Çocuk kendi girişini yaptı: çıkış serbest.
  selfLogin('KENDI_GIRISI'),

  /// Veli kod/QR üretti, çocuğun cihazı bağlandı: çıkış PIN ya da veli onayıyla.
  code('KOD'),

  /// Veli kendi cihazını çocuğa atadı: çıkış PIN ya da veli onayıyla.
  assign('ATA');

  const ChildLinkPath(this.wire);

  final String wire;

  static ChildLinkPath? parse(Object? wire) {
    for (final p in values) {
      if (p.wire == wire) return p;
    }
    return null;
  }
}

/// Çocuğun kendi ekranındaki adı (`yasGrubu`, sözleşme §4.1): 13–17 "Genç üye", 13 altı "Minik üye". Çocuğun kendi
/// ekranında "çocuk profili" sözü kullanılmaz.
enum ChildAgeGroup {
  teen('GENC'),
  junior('MINIK');

  const ChildAgeGroup(this.wire);

  final String wire;

  static ChildAgeGroup? parse(Object? wire) {
    for (final g in values) {
      if (g.wire == wire) return g;
    }
    return null;
  }
}

/// Oturumun profili ve açık bölümleri (`GET /api/v1/profil/erisim`, sözleşme `mobil-cocuk-profili.md` §4). Menüyü ve
/// rota korumasını bu çizer; asıl karar her istekte sunucudadır (403 `cocuk.*`).
///
/// Okunamazsa (eski sunucu, 404, ağ hatası) [adult] geçerlidir: yetişkin hiçbir zaman engellenmez.
@freezed
abstract class ChildAccess with _$ChildAccess {
  const factory ChildAccess({
    /// `profil: COCUK` → true; `YETISKIN` ya da başka değer → false.
    @Default(false) bool isChild,

    /// Açık bölümler. Yetişkinde dördü de.
    @Default(ChildAccess.allPermissions) Set<ChildPermission> permissions,

    /// `baglamaYolu`; yetişkinde null.
    ChildLinkPath? linkPath,

    /// `cikisOnayiGerekli`: düz çıkış 403 `cocuk.cikis_onayi_gerekli` döner, çıkış PIN/veli onayı ekranından (B2).
    @Default(false) bool logoutApprovalRequired,

    /// `pinTanimli`: false → PIN alanı yok, yalnız "Velimden iste" (B2).
    @Default(false) bool pinSet,

    /// `yasGrubu` (yalnız çocukta; eski sunucuda yok → null, ad gösterilmez).
    ChildAgeGroup? ageGroup,

    /// `veliBagli`: false → işi yapacak veli yok; "Velini davet et" (§4.2). Alan yoksa (eski sunucu) bağlı sayılır.
    @Default(true) bool parentLinked,
  }) = _ChildAccess;

  const ChildAccess._();

  static const allPermissions = {ChildPermission.game, ChildPermission.buan, ChildPermission.opportunity, ChildPermission.gift};

  /// Yetişkin (ya da erişim bilinmiyor): her şey açık.
  static const adult = ChildAccess();

  /// [p] bölümü açık mı? Yetişkinde hep true.
  bool allows(ChildPermission p) => !isChild || permissions.contains(p);
}

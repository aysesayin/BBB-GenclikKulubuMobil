import 'package:freezed_annotation/freezed_annotation.dart';

part 'profile_picture.freezed.dart';

/// Profil görselinin değiştirilebilirliği (`durum`, sözleşme `mobil-profil-gorseli.md` §2).
enum ProfilePictureStatus {
  /// `acik`: değiştirilebilir.
  open('acik'),

  /// `yenidenBaglan`: Bursa Hesabı ile bir kez yeniden giriş gerekir.
  reconnect('yenidenBaglan'),

  /// `yakinda`: özellik kapalı. Bilinmeyen değer de bu sayılır.
  comingSoon('yakinda'),

  /// `veliGerekli`: velinin kodla ya da PIN'le açtığı çocuk oturumu.
  parentRequired('veliGerekli');

  const ProfilePictureStatus(this.wire);

  final String wire;

  static ProfilePictureStatus parse(Object? wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return comingSoon;
  }
}

/// Görselin türü (`tur`); `durum` açık değilse null.
enum ProfilePictureKind {
  photo('fotograf'),
  avatar('avatar'),
  none('yok');

  const ProfilePictureKind(this.wire);

  final String wire;

  static ProfilePictureKind? parse(Object? wire) {
    for (final k in values) {
      if (k.wire == wire) return k;
    }
    return null;
  }
}

/// Seçilebilir hazır avatar. [name] panelden gelir (çevrilmez): avatarın altında yazar, ekran okuyucu etiketidir; [url] yalnız https ise dolu (değilse baş harfler).
@freezed
abstract class ProfileAvatarOption with _$ProfileAvatarOption {
  const factory ProfileAvatarOption({required String id, @Default('') String name, String? url}) = _ProfileAvatarOption;
}

/// `GET|PUT|POST|DELETE /api/v1/auth/bursa-hesap/profil/gorsel*` yanıtı: görselin son hâli ve yapılabilecekler.
/// Görsel Bursa Hesabı'nda durur; Gençlik Kulübü yalnız adresini bilir.
@freezed
abstract class ProfilePicture with _$ProfilePicture {
  const factory ProfilePicture({
    @Default(ProfilePictureStatus.comingSoon) ProfilePictureStatus status,
    ProfilePictureKind? kind,

    /// Görselin https adresi; null → adın baş harfleri.
    String? url,

    /// Seçili avatar; fotoğrafta ve görsel yokken null.
    String? avatarId,

    /// Yalnız 18 yaşını dolduran kişinin kendi profilinde true.
    @Default(false) bool photoUploadable,

    /// Yaş grubuna uygun avatarlar, gösterim sırasıyla.
    @Default(<ProfileAvatarOption>[]) List<ProfileAvatarOption> avatars,
  }) = _ProfilePicture;

  const ProfilePicture._();

  /// "Kaldır" düğmesi: yalnız fotoğraf ya da avatar varken.
  bool get removable => kind == ProfilePictureKind.photo || kind == ProfilePictureKind.avatar;

  /// "Fotoğrafını değiştir" düğmesi çizilir mi (site `gorselDegistirilebilir`): `acik` ve yapılacak bir iş varsa ya da
  /// yeniden bağlanınca olacaksa. `yakinda` ve `veliGerekli`de düğme yok.
  bool get changeable => switch (status) {
    ProfilePictureStatus.reconnect => true,
    ProfilePictureStatus.open => avatars.isNotEmpty || photoUploadable || removable,
    _ => false,
  };
}

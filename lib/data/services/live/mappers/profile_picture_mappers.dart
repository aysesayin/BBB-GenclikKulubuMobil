import '../../../models/profile/profile_picture.dart';
import 'profile_mappers.dart';

/// `ProfilGorseliDto` → [ProfilePicture] (sözleşme `mobil-profil-gorseli.md` §2). Mock fixture'ı da aynı biçimdedir.
///
/// Adresler yalnız https ise kullanılır (site `gorselAdresi`); değilse baş harfler çizilir. Kimliği olmayan avatar
/// seçilemeyeceği için atlanır.
abstract final class ProfilePictureMappers {
  static ProfilePicture picture(Map<String, dynamic> j) {
    final status = ProfilePictureStatus.parse(j['durum']);
    final avatars = j['avatarlar'];
    return ProfilePicture(
      status: status,
      kind: status == ProfilePictureStatus.open ? ProfilePictureKind.parse(j['tur']) : null,
      url: ProfileMappers.avatarUrl(j['adres']),
      avatarId: _opt(j['avatarId']),
      photoUploadable: j['fotografYuklenebilir'] == true,
      avatars: [
        if (avatars is List)
          for (final a in avatars.whereType<Map>())
            if (_opt(a['id']) case final id?)
              ProfileAvatarOption(id: id, name: _opt(a['ad']) ?? '', url: ProfileMappers.avatarUrl(a['adres'])),
      ],
    );
  }

  static String? _opt(Object? v) {
    final s = v is String ? v.trim() : '';
    return s.isEmpty ? null : s;
  }
}

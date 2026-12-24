import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/profile_picture.dart';
import 'live/mappers/profile_picture_mappers.dart';

/// Profil görseli (mock). Okuma fixture'dan (`users.me.profile-picture.json`, çocukta
/// `users.me.children._.profile-picture.json`; canlı biçimde), değişiklik bu nesnenin belleğinde: avatar seçimi
/// seçili avatarı, fotoğraf türü, kaldırma görselin yokluğunu yazar. Mock fotoğrafın https adresi olmadığından
/// yüklenen fotoğrafta baş harfler çizilir. Canlısı [LiveProfilePictureService].
///
/// [childId] boşsa kişinin kendisi; [key] `Idempotency-Key`'dir (mock'ta kullanılmaz).
class ProfilePictureService {
  ProfilePictureService(this._client);

  final DioClient _client;
  final Map<String, ProfilePicture> _state = {};

  Future<ApiResult<ProfilePicture>> picture({String? childId}) async {
    final slot = childId ?? '';
    if (_state[slot] case final saved?) return Success(saved);
    final result = await _client.get(
      childId == null ? ApiEndpoints.profilePicture : ApiEndpoints.childProfilePicture(childId),
      parse: (d) => ProfilePictureMappers.picture(Json.map(d)),
    );
    if (result case Success(:final data)) _state[slot] = data;
    return result;
  }

  Future<ApiResult<ProfilePicture>> selectAvatar(String avatarId, {String? childId, required String key}) => _change(childId, (p) {
    final avatar = p.avatars.where((a) => a.id == avatarId).firstOrNull;
    if (avatar == null) return const Failure(NotFoundException(code: 'profil_gorseli.avatar_bulunamadi'));
    return Success(p.copyWith(kind: ProfilePictureKind.avatar, avatarId: avatar.id, url: avatar.url));
  });

  /// Yalnız kişinin kendi profiline. [mime]: `image/jpeg` · `image/png` · `image/webp`.
  Future<ApiResult<ProfilePicture>> uploadPhoto({required String path, required String mime, required String key}) => _change(
    null,
    (p) => p.photoUploadable
        ? Success(p.copyWith(kind: ProfilePictureKind.photo, avatarId: null, url: null))
        : const Failure(ForbiddenException(code: 'profil_gorseli.yas_siniri')),
  );

  Future<ApiResult<ProfilePicture>> remove({String? childId, required String key}) =>
      _change(childId, (p) => Success(p.copyWith(kind: ProfilePictureKind.none, avatarId: null, url: null)));

  Future<ApiResult<ProfilePicture>> _change(String? childId, ApiResult<ProfilePicture> Function(ProfilePicture p) apply) async {
    final current = await picture(childId: childId);
    if (current case Failure(:final error)) return Failure(error);
    final next = apply(current.dataOrNull!);
    if (next case Success(:final data)) _state[childId ?? ''] = data;
    return next;
  }
}

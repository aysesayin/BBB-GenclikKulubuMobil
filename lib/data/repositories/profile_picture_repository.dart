import '../../core/network/api_result.dart';
import '../models/profile/profile_picture.dart';
import '../services/profile_picture_service.dart';

/// Profil görseli: hazır avatar seç, fotoğraf yükle (yalnız 18+ kendi profili), kaldır. [childId] boşsa kişinin kendisi
/// (veli bağlı çocuğunda `GET profil/cocuklar`'daki `id`). [key] gönderim başına `Idempotency-Key`'dir: yanıt alınamazsa
/// aynı key'le yeniden denenir, yeni seçimde yenilenir. Hepsi görselin son hâlini döner.
abstract interface class ProfilePictureRepository {
  Future<ApiResult<ProfilePicture>> picture({String? childId});

  Future<ApiResult<ProfilePicture>> selectAvatar(String avatarId, {String? childId, required String key});

  Future<ApiResult<ProfilePicture>> uploadPhoto({required String path, required String mime, required String key});

  Future<ApiResult<ProfilePicture>> remove({String? childId, required String key});
}

class ProfilePictureRepositoryImpl implements ProfilePictureRepository {
  ProfilePictureRepositoryImpl(this._service);

  final ProfilePictureService _service;

  @override
  Future<ApiResult<ProfilePicture>> picture({String? childId}) => _service.picture(childId: childId);

  @override
  Future<ApiResult<ProfilePicture>> selectAvatar(String avatarId, {String? childId, required String key}) =>
      _service.selectAvatar(avatarId, childId: childId, key: key);

  @override
  Future<ApiResult<ProfilePicture>> uploadPhoto({required String path, required String mime, required String key}) =>
      _service.uploadPhoto(path: path, mime: mime, key: key);

  @override
  Future<ApiResult<ProfilePicture>> remove({String? childId, required String key}) => _service.remove(childId: childId, key: key);
}

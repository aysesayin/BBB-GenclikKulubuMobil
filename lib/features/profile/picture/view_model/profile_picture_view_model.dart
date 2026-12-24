import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/uuid.dart';
import '../../../../data/models/profile/profile_picture.dart';
import '../../../../data/repositories/profile_picture_repository.dart';
import '../../view_model/picked_document.dart';
import 'profile_photo_check.dart';

/// Pencerede süren işlem.
enum ProfilePictureAction { save, remove }

/// Başarılı değişikliğin sonucu (duyuru metni): yeni görsel ya da kaldırıldı.
enum ProfilePictureOutcome { changed, removed }

/// Gönderilecek, cihazda denetlenmiş fotoğraf.
class PickedPhoto {
  const PickedPhoto({required this.path, required this.name, required this.mime});

  final String path, name, mime;
}

/// Profil görseli (site `ProfilGorseli.vue` + `ProfilGorseliDiyalogu.vue`): ekran açılınca görsel bilgisi bir kez okunur;
/// yapılacak bir şey yoksa (okunamadı, uç yok 404, `yakinda`, `veliGerekli`) düğme çizilmez ve hata gösterilmez.
///
/// Pencere seçimi "Kaydet"e kadar yalnız önizlemededir; avatar ile fotoğraf birbirinin yerine geçer. `Idempotency-Key`
/// işlem başına: yanıt alınamazsa (ağ hatası) aynı işlem aynı key'le yeniden denenir, seçim değişince key yenilenir.
///
/// [enabled] false ya da [_repo] yok (DI'da kayıtlı değil) → hiç istek atılmaz, düğme yok (ör. velinin kodla ya da PIN'le
/// bağladığı çocuk cihazı). [childId] dolu
/// → velinin bağlı çocuğu (yalnız avatar). [readHead] dosyanın ilk baytlarını okur (yalnız testte verilir).
class ProfilePictureViewModel extends BaseViewModel {
  ProfilePictureViewModel(
    this._repo, {
    this.childId,
    this.enabled = true,
    String Function()? keyFactory,
    Future<AppException?> Function()? reconnect,
    Future<Uint8List?> Function(String path)? readHead,
  }) : _newKey = keyFactory ?? uuidV4,
       _reconnect = reconnect,
       _readHead = readHead ?? _fileHead;

  final ProfilePictureRepository? _repo;
  final String? childId;
  final bool enabled;
  final String Function() _newKey;
  final Future<AppException?> Function()? _reconnect;
  final Future<Uint8List?> Function(String path) _readHead;

  /// Başarıda görselin yeni hâli (profil ve oturum kullanıcısı hemen güncellensin diye ekran bağlar).
  void Function(ProfilePicture picture)? onChanged;

  ProfilePicture? _info;
  ProfilePicture? get info => _info;

  /// 503 `profil_gorseli.kapali`: özellik kapandı, pencere kapanınca düğme de gider.
  bool _closed = false;

  /// "Fotoğrafını değiştir" düğmesi çizilir mi.
  bool get showButton => _active && !_closed && (_info?.changeable ?? false);

  bool get _active => enabled && _repo != null;

  Future<void> load() async {
    final repo = _repo;
    if (repo == null || !enabled) return;
    final result = await repo.picture(childId: childId);
    if (isDisposed) return;
    _info = result.dataOrNull;
    notify();
  }

  // --- Pencere ---

  String? _selectedAvatar;
  String? get selectedAvatar => _photo == null ? _selectedAvatar : null;

  PickedPhoto? _photo;
  PickedPhoto? get photo => _photo;

  /// Fotoğraf alanının sorunu: cihazdaki denetim ([ProfilePhotoIssue]) ya da sunucunun dosya hatası ([photoError]).
  ProfilePhotoIssue? _photoIssue;
  ProfilePhotoIssue? get photoIssue => _photoIssue;
  AppException? _photoError;
  AppException? get photoError => _photoError;

  AppException? _error;
  AppException? get error => _error;

  ProfilePictureAction? _busy;
  ProfilePictureAction? get busy => _busy;

  bool _reconnectNeeded = false;

  /// Bursa Hesabı izni yetmiyor: pencerede yalnız "Yeniden bağlan".
  bool get reconnectNeeded => _reconnectNeeded;

  bool _reconnecting = false;
  bool get reconnecting => _reconnecting;

  ({ProfilePictureAction action, String value})? _key;

  bool get avatarChanged => _selectedAvatar != null && _selectedAvatar != _info?.avatarId;

  bool get canSave => _photo != null || avatarChanged;

  /// Önizlemedeki adres: seçilen (henüz kaydedilmemiş) avatar ya da mevcut görsel. Fotoğraf seçiliyse [photo].
  String? get previewUrl {
    final info = _info;
    if (info == null) return null;
    if (avatarChanged) return info.avatars.where((a) => a.id == _selectedAvatar).firstOrNull?.url;
    return info.url;
  }

  /// Pencere açılırken: seçim mevcut görselden başlar.
  void beginEdit() {
    _selectedAvatar = _info?.avatarId;
    _photo = null;
    _photoIssue = null;
    _photoError = null;
    _error = null;
    _key = null;
    _reconnectNeeded = _info?.status == ProfilePictureStatus.reconnect;
    notify();
  }

  void selectAvatar(String id) {
    _photo = null;
    _photoIssue = null;
    _photoError = null;
    _error = null;
    _selectedAvatar = id;
    _key = null;
    notify();
  }

  /// Seçilen dosyayı cihazda denetler (JPEG, PNG ya da WebP; en çok 10 MB) ve önizlemeye alır.
  Future<void> pickPhoto(PickedDocument file) async {
    _photo = null;
    _photoError = null;
    _error = null;
    _key = null;
    final (issue, mime) = await checkProfilePhoto(file, _readHead);
    if (isDisposed) return;
    _photoIssue = issue;
    if (mime != null) {
      _selectedAvatar = _info?.avatarId;
      _photo = PickedPhoto(path: file.path, name: file.name, mime: mime);
    }
    notify();
  }

  /// Seçili fotoğraf ya da avatar kaydedilir. null → kaydedilmedi (hata alanlarda).
  Future<ProfilePictureOutcome?> save() async {
    final repo = _repo;
    final photo = _photo;
    final avatarId = _selectedAvatar;
    if (repo == null) return null;
    if (photo != null) {
      return _run(ProfilePictureAction.save, (key) => repo.uploadPhoto(path: photo.path, mime: photo.mime, key: key));
    }
    if (avatarId != null && avatarChanged) {
      return _run(ProfilePictureAction.save, (key) => repo.selectAvatar(avatarId, childId: childId, key: key));
    }
    return null;
  }

  Future<ProfilePictureOutcome?> remove() async {
    final repo = _repo;
    if (repo == null) return null;
    return _run(ProfilePictureAction.remove, (key) => repo.remove(childId: childId, key: key));
  }

  /// Uygulama içi pencerede Bursa Hesabı girişini yeniler; olursa bilgi yeniden okunur.
  Future<void> reconnect() async {
    final run = _reconnect;
    if (run == null || _reconnecting) return;
    _reconnecting = true;
    _error = null;
    notify();
    final error = await run();
    if (isDisposed) return;
    _reconnecting = false;
    if (error == null) {
      await load();
      if (isDisposed) return;
      beginEdit();
      return;
    }
    if (error is! CancelledException) _error = error;
    notify();
  }

  Future<ProfilePictureOutcome?> _run(ProfilePictureAction action, Future<ApiResult<ProfilePicture>> Function(String key) send) async {
    if (_busy != null) return null;
    _error = null;
    if (_key?.action != action) _key = (action: action, value: _newKey());
    _busy = action;
    notify();
    final result = await send(_key!.value);
    if (isDisposed) return null;
    _busy = null;
    switch (result) {
      case Success(:final data):
        _key = null;
        _info = data;
        _photo = null;
        _selectedAvatar = data.avatarId;
        notify();
        onChanged?.call(data);
        return data.kind == ProfilePictureKind.none ? ProfilePictureOutcome.removed : ProfilePictureOutcome.changed;
      case Failure(:final error):
        _fail(error);
        notify();
        return null;
    }
  }

  static const _fileCodes = {
    'profil_gorseli.cok_buyuk',
    'profil_gorseli.tur_izinsiz',
    'profil_gorseli.cozulemedi',
    'profil_gorseli.zararli',
  };

  static const closedCode = 'profil_gorseli.kapali';
  static const avatarGoneCode = 'profil_gorseli.avatar_bulunamadi';
  static const _reconnectCodes = {'profil_gorseli.scope_yetersiz', 'merkezi_kimlik.yeniden_giris'};

  void _fail(AppException e) {
    // Yanıt yok: key korunur, aynı işlem yeniden denenebilir.
    if (e is NetworkException) {
      _error = e;
      return;
    }
    _key = null;
    if (_reconnectCodes.contains(e.code) || e is UnauthorizedException) {
      _reconnectNeeded = true;
      return;
    }
    if (_fileCodes.contains(e.code)) {
      _photo = null;
      _photoIssue = null;
      _photoError = e;
      return;
    }
    if (e.code == avatarGoneCode) {
      _selectedAvatar = _info?.avatarId;
      unawaited(load());
    }
    if (e.code == closedCode) _closed = true;
    _error = e;
  }

  static Future<Uint8List?> _fileHead(String path) async {
    try {
      final raf = await File(path).open();
      try {
        return await raf.read(16);
      } finally {
        await raf.close();
      }
    } on FileSystemException {
      return null;
    }
  }
}

import 'dart:typed_data';

import '../../view_model/picked_document.dart';

/// Cihazdaki fotoğraf denetiminin sorunu (site `dosyaDenetle` + `PROFIL_FOTOGRAFI_KURALI`).
enum ProfilePhotoIssue {
  /// JPEG, PNG ya da WebP değil (HEIC dahil).
  type,

  /// 10 MB'tan büyük.
  size,
}

/// Profil fotoğrafının üst sınırı (sözleşme §3, sunucu 413 `profil_gorseli.cok_buyuk`).
const profilePhotoMaxBytes = 10 * 1024 * 1024;

/// Fotoğrafı göndermeden önce denetler: önce boyut, sonra tür. Tür adından değil ilk baytlarından bakılır (sunucu da
/// öyle yapar). Sonuç: (sorun, MIME); geçerse sorun null.
Future<(ProfilePhotoIssue?, String?)> checkProfilePhoto(PickedDocument file, Future<Uint8List?> Function(String path) readHead) async {
  if (file.sizeBytes > profilePhotoMaxBytes) return (ProfilePhotoIssue.size, null);
  final mime = profilePhotoMime(await readHead(file.path));
  return mime == null ? (ProfilePhotoIssue.type, null) : (null, mime);
}

/// İlk baytlardan MIME: JPEG `FF D8 FF`, PNG `89 50 4E 47 0D 0A 1A 0A`, WebP `RIFF????WEBP`; başkası null.
String? profilePhotoMime(Uint8List? head) {
  if (head == null) return null;
  bool at(int offset, List<int> bytes) {
    if (head.length < offset + bytes.length) return false;
    for (var i = 0; i < bytes.length; i++) {
      if (head[offset + i] != bytes[i]) return false;
    }
    return true;
  }

  if (at(0, const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return 'image/png';
  if (at(0, const [0x52, 0x49, 0x46, 0x46]) && at(8, const [0x57, 0x45, 0x42, 0x50])) return 'image/webp';
  return null;
}

import 'package:flutter/foundation.dart';

/// Belgenin sunucudaki durumu (`BelgeDurumu`). Yeni yüklenen belge taranır; ancak [active] olunca başvuru
/// kriterlerinde sayılır.
enum DocumentState { uploading, scanning, active, rejected, expired, deleted, unknown }

/// Kriterlerin aradığı belge türleri (`belgeTipi`); site ile aynı liste. Türsüz belge null'dır.
abstract final class DocumentTypes {
  static const parentConsent = 'VELI_IZIN_BELGESI';
  static const all = <String?>[null, parentConsent];
}

/// "Belgelerim" öğesi (canlı `dosya/belgelerim` → `BelgeOzeti`).
@immutable
class UserDocument {
  const UserDocument({
    required this.id,
    required this.fileName,
    required this.state,
    required this.createdAt,
    this.type,
    this.validUntil,
  });

  final String id, fileName;
  final DocumentState state;
  final DateTime createdAt;

  /// `belgeTipi` (ör. [DocumentTypes.parentConsent]); türsüz belge null.
  final String? type;
  final DateTime? validUntil;
}

import 'dart:typed_data';

import 'package:freezed_annotation/freezed_annotation.dart';

import '../buan/buan_task.dart';

part 'photo_report.freezed.dart';
part 'photo_report.g.dart';

/// Gönderi konusu. Canlıda [id] sözleşmedeki kod (`ULASIM`, `PARK_BAHCE` …) ve [label] boştur: ekran kodu yerelleştirir.
@freezed
abstract class ReportCategory with _$ReportCategory {
  const factory ReportCategory({required String id, @Default('') String label}) = _ReportCategory;

  factory ReportCategory.fromJson(Map<String, dynamic> json) => _$ReportCategoryFromJson(json);
}

/// Gönderi türü (Güzellik / Sorun / Fikir). Canlıda her `FIKIR` ve `FOTOGRAF` görevi bir türdür: [id] görev kodu,
/// [label] görev adı, [reward] tutar, [categories] `turVerisi.konular`, [theme] `turVerisi.tema`.
@freezed
abstract class PhotoReportType with _$PhotoReportType {
  const PhotoReportType._();

  const factory PhotoReportType({
    required String id,
    required String label,
    required int reward,
    @Default(true) bool requiresPhoto,
    @Default(<ReportCategory>[]) List<ReportCategory> categories,

    /// Fotoğraf görevinin teması: `GUZELLIK` | `SORUN` (sorun görünümü buna göre, sekme sırasına göre değil).
    String? theme,

    /// Not / fikir metninin sınırları (canlı: FIKIR 20–1000, FOTOGRAF 10–500). null → tür varsayılanı.
    int? minTextLength,
    int? maxTextLength,

    /// Kişi durumu: yapılabilir değilse form kapalıdır ve nedeni yazar (onay bekliyor, hak doldu, yaş).
    @JsonKey(unknownEnumValue: BuanTaskStatus.available) @Default(BuanTaskStatus.available) BuanTaskStatus status,
    @JsonKey(unknownEnumValue: BuanTaskLock.none) @Default(BuanTaskLock.none) BuanTaskLock lock,
    DateTime? availableAt,
    int? minAge,
    int? maxAge,
  }) = _PhotoReportType;

  factory PhotoReportType.fromJson(Map<String, dynamic> json) => _$PhotoReportTypeFromJson(json);

  /// Şu an gönderilebilir mi (kişi durumu yapılabilir).
  bool get open => status == BuanTaskStatus.available;

  /// Birden çok konu varsa vatandaş seçer (sunucuda zorunlu); tek konuluda konu sabittir.
  bool get topicRequired => categories.length > 1;
}

enum ReportStatus {
  @JsonValue('approved')
  approved,
  @JsonValue('pending')
  pending,
  @JsonValue('rejected')
  rejected,
}

/// Gönderilerim satırı (moderasyon durumuyla).
@freezed
abstract class PhotoReport with _$PhotoReport {
  const factory PhotoReport({
    required String id,
    required String title,
    required DateTime createdAt,
    @Default('') String typeLabel,
    @Default(ReportStatus.pending) ReportStatus status,

    /// "Belediyeye iletildi", "Görsel net değil" gibi moderatör notu (canlıda ret gerekçesi).
    String? statusNote,
    @Default(0) int reward,
    String? thumbnailUrl,

    /// Canlı fotoğraf gönderisinin belgesi: önizleme `GET dosya/{id}?goruntule=true` ile yalnız sahibine. Fikirde ve
    /// saklama süresi dolup silinmiş fotoğrafta null.
    String? documentId,

    /// Konu kodu (canlı `konu`: `ULASIM` …); ekran yerelleştirir.
    String? topic,

    /// Fotoğraf gönderisi mi (canlı `tur: FOTOGRAF`); fikirde false.
    @Default(true) bool photo,
  }) = _PhotoReport;

  factory PhotoReport.fromJson(Map<String, dynamic> json) => _$PhotoReportFromJson(json);
}

/// Gönderim taslağı. Mock: multipart. Canlı: fotoğraf `BUAN_FOTOGRAF` belgesi olarak yüklenir, ardından
/// `buan/gorevler/{kod}/tamamla {metin, konu?, belgeId?, konum?}`. JSON değildir.
class PhotoReportDraft {
  const PhotoReportDraft({
    required this.typeId,
    required this.categoryId,
    required this.note,
    this.photo,
    this.photoName,
    this.photoMime,
    this.latitude,
    this.longitude,
  });

  /// [categoryId] null → konu gönderilmez (tek konulu görevde sunucu doldurur).
  final String typeId, note;
  final String? categoryId;
  final Uint8List? photo;
  final String? photoName;

  /// `image/jpeg` | `image/png` | `image/webp` (sunucu HEIC kabul etmez).
  final String? photoMime;

  /// Yalnız kullanıcı formda açıkça eklediyse; 4 ondalığa yuvarlanmış.
  final double? latitude, longitude;
}

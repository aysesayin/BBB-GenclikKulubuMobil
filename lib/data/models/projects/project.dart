import 'package:freezed_annotation/freezed_annotation.dart';

import '../services/facility.dart';

part 'project.freezed.dart';
part 'project.g.dart';

/// Belediyenin dönemsel projesi (canlı `GET projeler`, `ProjeOzetDto`): yalnız etkin (yayında, tarih aralığında) ve en az
/// bir görünür programı olan projeler gelir. Projedeki programlar havuz, spor okulu ve tenis listelerinde yoktur
/// (`projeDisi`), yalnız proje sayfasında görünür.
@freezed
abstract class ProjectSummary with _$ProjectSummary {
  const factory ProjectSummary({
    required String id,
    required String name,
    required String slug,

    /// Kısa açıklama (`kisaAciklama`); boş → yok.
    @Default('') String summary,

    /// Paneldeki ikon anahtarı (sitedeki ikon kataloğu, ör. `swim`); boş → yıldız.
    @Default('') String icon,

    /// Kapak görseli adresi (canlı `kapakMedyaId`, 800 px); null → yok.
    String? coverUrl,

    /// Panelde "menüde göster" açık: ana sayfadaki Projeler bölümünde yalnız bunlar.
    @Default(true) bool showInMenu,
    @Default(0) int programCount,
    @Default(0) int facilityCount,

    /// Proje kapsamındaki tesisler (ana sayfadaki kulvarlar; `projeler/{slug}`'tan). Liste ucu vermez: boş → bilinmiyor.
    @Default(<ProjectFacility>[]) List<ProjectFacility> facilities,
  }) = _ProjectSummary;

  factory ProjectSummary.fromJson(Map<String, dynamic> json) => _$ProjectSummaryFromJson(json);
}

/// Proje kapsamındaki tesis ve projedeki program sayısı.
@freezed
abstract class ProjectFacility with _$ProjectFacility {
  const factory ProjectFacility({
    required String id,
    required String name,
    @Default('') String slug,
    @Default(0) int programCount,
  }) = _ProjectFacility;

  factory ProjectFacility.fromJson(Map<String, dynamic> json) => _$ProjectFacilityFromJson(json);
}

/// Proje sayfasının üst bilgisi (canlı `GET projeler/{slug}`, `ProjeDetayDto`).
@freezed
abstract class ProjectDetail with _$ProjectDetail {
  const factory ProjectDetail({
    required String id,
    required String name,
    required String slug,
    @Default('') String summary,
    @Default('') String icon,
    String? coverUrl,

    /// Tanıtım (düz metin, boş satırla ayrılmış paragraflar); boş → yok.
    @Default('') String intro,
    DateTime? startDate,
    DateTime? endDate,
    @Default(0) int programCount,
    @Default(<ProjectFacility>[]) List<ProjectFacility> facilities,
  }) = _ProjectDetail;

  factory ProjectDetail.fromJson(Map<String, dynamic> json) => _$ProjectDetailFromJson(json);
}

/// Projedeki program: liste satırı ([item]) ve yürütüldüğü tesis.
class ProjectProgram {
  const ProjectProgram({required this.item, required this.facilityId, required this.facilityName, this.termName = ''});

  final ServiceItem item;
  final String facilityId, facilityName;

  /// Dönemin tam adı ("2026-2027 Yetişkin Kış Sezonu 5. Dönem"); boş → bilinmiyor.
  final String termName;
}

/// Proje sayfası: üst bilgi ve projenin bütün programları (sunucu sırasıyla).
class ProjectPage {
  const ProjectPage({required this.project, required this.programs});

  final ProjectDetail project;
  final List<ProjectProgram> programs;
}

/// Bir hizmet ekranında (ör. Havuzlar) öne çıkan proje: o branştaki program ve tesis sayısı.
class ProjectHighlight {
  const ProjectHighlight({required this.project, required this.programCount, required this.facilityCount, required this.free});

  final ProjectSummary project;
  final int programCount, facilityCount;

  /// O branştaki programların hepsi ücretsiz.
  final bool free;
}

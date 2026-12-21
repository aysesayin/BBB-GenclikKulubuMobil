import '../services/session.dart';

/// Antrenman branşı (web `/branslar`): kulübün eğitmenle yürüyen, aylık aidatlı branşları. Spor okulu programlarından
/// ayrıdır; online başvurusu yoktur (sporcuyu eğitmen kaydeder).
class TrainingBranch {
  const TrainingBranch({
    required this.name,
    required this.slug,
    this.info,
    this.icon = '',
    this.coverUrl,
    this.monthlyFee = 0,
    this.groupCount = 0,
  });

  final String name;

  /// Sayfanın anahtarı (`/branslar/{slug}`).
  final String slug;

  /// Kısa açıklama; panelde yazılmadıysa null.
  final String? info;

  /// Panelde seçilen ikon anahtarı (`swim` …).
  final String icon;

  /// Kapak görseli; panelden girilmediyse null (yerine başka görsel konmaz).
  final String? coverUrl;

  /// Aylık aidat (TL); 0 → tutar yazılmaz.
  final num monthlyFee;

  /// Açık antrenman grubu sayısı (yalnız listede).
  final int groupCount;
}

/// Branş sayfası: branş + tanıtım + antrenman grupları.
class TrainingBranchDetail {
  const TrainingBranchDetail({required this.branch, this.about, this.groups = const []});

  final TrainingBranch branch;

  /// Tanıtım: sunucuda temizlenmiş HTML (backend 0.44.0; eski düz kayıt `<p>` paragraflarıyla gelir). Ekranda
  /// `SafeHtmlText` ile çizilir; panelde girilmediyse (ya da görünür metni yoksa) null.
  final String? about;
  final List<TrainingGroup> groups;
}

/// Antrenman sezonu (`sezon {ad, baslangic, bitis}`; tarihler gün, saat yok).
class TrainingSeason {
  const TrainingSeason({required this.name, required this.start, required this.end});

  final String name;
  final DateTime start, end;
}

/// Katılım şartındaki yaş sınırının türü.
enum TrainingAgeKind { none, age, birthYear }

/// Antrenman grubu ("Yüzme Alt Yapı"): tesis, katılım şartı, gün ve saat.
class TrainingGroup {
  const TrainingGroup({
    required this.id,
    required this.name,
    this.facilityName = '',
    this.facilitySlug = '',
    this.ageKind = TrainingAgeKind.none,
    this.min,
    this.max,
    this.gender = Gender.unknown,
    this.ruleNote,
    this.days = const [],
    this.start = '',
    this.end = '',
    this.capacity = 0,
    this.remaining,
    this.full = false,
    this.season,
  });

  final String id, name;

  /// Tesisin adı ve sayfası; adresi yoksa satır açılmaz.
  final String facilityName, facilitySlug;

  final TrainingAgeKind ageKind;

  /// Yaş ya da doğum yılı sınırları ([ageKind]'a göre).
  final int? min, max;

  /// Tek cinsiyete açıksa o; herkese açıksa [Gender.unknown].
  final Gender gender;

  /// Panelde yazılan ek şart.
  final String? ruleNote;

  /// 1 = Pazartesi … 7 = Pazar.
  final List<int> days;

  /// "17:00".
  final String start, end;
  final int capacity;

  /// Kalan yer (`kalanKontenjan`: kontenjan − pasif dışındaki sporcular, en az 0); kontenjansız grupta null.
  final int? remaining;

  /// `doluMu`: kalan yer 0.
  final bool full;

  /// Grubun sezonu; sezonsuz eski grupta null. Sunucu yalnız açık sezonun (ya da sezonsuz) gruplarını döner.
  final TrainingSeason? season;
}

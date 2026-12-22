/// Eğitmenin eklediği ve hesapla eşleşen, üyenin kabulünü bekleyen sporcu kaydı (GK-038; site `AntrenmanOnayKarti`,
/// `OnayBekleyenKayit`). Kabul edilene kadar aidat yazılmaz ve Aidatlarım'da aidat kartı olarak görünmez.
class TrainingApproval {
  const TrainingApproval({
    required this.athleteId,
    required this.name,
    this.childId,
    this.branch = '',
    this.branchSlug = '',
    this.group = '',
    this.facility = '',
    this.days = const [],
    this.start = '',
    this.end = '',
    this.monthlyFee = 0,
    this.deadline,
    this.institutionId,
    this.missingConsents = const [],
    this.textsUnpublished = false,
  });

  /// Sporcu kaydının kimliği (`kabul` / `reddet` ucuna gider).
  final String athleteId;
  final String name;

  /// Kayıt çocuğunsa çocuğun kimliği (kartta "Çocuğunuz" etiketi); veli onaylar.
  final String? childId;
  final String branch, branchSlug, group, facility;

  /// 1 = Pazartesi … 7 = Pazar.
  final List<int> days;

  /// "18:00".
  final String start, end;
  final num monthlyFee;

  /// Bu güne kadar yanıtlanmazsa kayıt kapanır (gün; saat yok).
  final DateTime? deadline;

  /// Hukuki metinlerin kurumu (aidatın gelir sahibi): Onaylarım bu kurumun setiyle açılır; null = genel set.
  final String? institutionId;

  /// Kabulden önce onaylanacak metin tipleri (`KVKK`, `AYDINLATMA` …); boşsa doğrudan kabul edilir.
  final List<String> missingConsents;

  /// Kurumun metni yayında değil: kabul şimdilik kapalı.
  final bool textsUnpublished;

  bool get isChild => childId != null && childId!.isNotEmpty;

  /// Metinler yayında ama kişi güncel sürümleri onaylamamış: önce Onaylarım.
  bool get consentMissing => !textsUnpublished && missingConsents.isNotEmpty;

  /// "Kaydı kabul et" kapalı (site `kabulKapali`).
  bool get acceptClosed => textsUnpublished || consentMissing;
}

/// Gençlik Kulübü onay metinleri (veri sorumlusu GK'dir; Bursa Hesabı'nın onayları değil). Eksik ya da eski sürümlü
/// onay varken program kaydı `sepet.onay_eksik` ile reddedilir.
enum ConsentType { kvkk, disclosure, privacy, registrationTerms, healthDeclaration, unknown }

/// `OnayDurumuGorunumu {tip, metinId, surum, baslik, icerik, onaylananSurum, onayTarihi, guncelMi}`.
class ConsentStatus {
  const ConsentStatus({
    required this.type,
    required this.current,
    this.textId,
    this.title,
    this.content,
    this.approvedAt,
  });

  final ConsentType type;

  /// Yürürlükteki metnin kimliği; tipte yayımlanmış metin yoksa null (onay istenmez).
  final String? textId;
  final String? title, content;
  final DateTime? approvedAt;

  /// Yürürlükteki sürüm onaylı.
  final bool current;

  /// Onay bekliyor: güncel değil ve onaylanacak metin var.
  bool get pending => !current && textId != null;

  /// Bir sürümü daha önce onaylandı.
  bool get given => approvedAt != null;
}

/// `POST profil/onaylar` → `OnaylamaYaniti {yeniOnaySayisi, eksikTipler}`.
class ConsentApproveResult {
  const ConsentApproveResult({required this.newCount});

  final int newCount;
}

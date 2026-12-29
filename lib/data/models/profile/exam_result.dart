/// Sınav sonuçlarım (`GET sinav-sonuclarim`, yalnız canlı): kişinin ve 18 yaşından küçük çocuklarının yayındaki
/// sonuçları. Sonuç bilgi amaçlıdır: "kazandı / kaybetti" ayrımı yoktur. Düz sınıflar.
library;

import 'account_extras.dart' show parseServerTime;

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

/// Listedeki sonuç (`SinavSonucumDto`). [childName] doluysa çocuğun sonucudur (veli görüyor).
class ExamResult {
  const ExamResult({required this.id, required this.examName, required this.placeName, this.date, this.publishedAt, this.childId, this.childName});

  factory ExamResult.fromJson(Map<String, dynamic> j) => ExamResult(
    id: (j['id'] ?? '').toString(),
    examName: (j['sinavAdi'] ?? '').toString(),
    placeName: (j['tesisAdi'] ?? '').toString(),
    // `2027-01-31`: gün; saat dilimine çevrilmez.
    date: j['tarih'] is String ? DateTime.tryParse(j['tarih'] as String) : null,
    publishedAt: parseServerTime(j['yayinAni']),
    childId: _text(j['cocukId']),
    childName: _text(j['cocukAdi']),
  );

  final String id, examName, placeName;
  final DateTime? date, publishedAt;
  final String? childId, childName;
}

/// Ek alanın türü (`SonucEkAlanTipi`); bilinmeyen tür metin gibi yazılır.
enum ExamFieldType { text, number, date, choice }

/// Kurumun sınava özel tanımladığı ek bilgi (`SinavSonucumEkAlanDto`). Sayı `12.5`, tarih `2027-01-31` gelir.
class ExamResultField {
  const ExamResultField({required this.name, required this.type, required this.value});

  factory ExamResultField.fromJson(Map<String, dynamic> j) => ExamResultField(
    name: (j['ad'] ?? '').toString(),
    type: switch (j['tip']) {
      'SAYI' => ExamFieldType.number,
      'TARIH' => ExamFieldType.date,
      'SECIM' => ExamFieldType.choice,
      _ => ExamFieldType.text,
    },
    value: (j['deger'] ?? '').toString(),
  );

  final String name, value;
  final ExamFieldType type;
}

/// Sonucun ayrıntısı (`SinavSonucumDetayDto`). Kurumun kapattığı ya da boş bıraktığı alan null gelir ve çizilmez.
/// [typeText] ve [generalText] temizlenmiş HTML'dir.
class ExamResultDetail {
  const ExamResultDetail({
    required this.exam,
    this.typeName,
    this.typeText,
    this.score,
    this.rank,
    this.participantCount,
    this.note,
    this.fields = const [],
    this.generalText,
    this.hasReport = false,
  });

  factory ExamResultDetail.fromJson(Map<String, dynamic> j) => ExamResultDetail(
    exam: ExamResult.fromJson(j['sinav'] is Map ? (j['sinav'] as Map).cast<String, dynamic>() : const {}),
    typeName: _text(j['turAdi']),
    typeText: _text(j['turMetni']),
    score: _number(j['puan']),
    rank: _number(j['sira'])?.toInt(),
    participantCount: _number(j['katilimciSayisi'])?.toInt(),
    note: _text(j['not']),
    fields: [
      for (final f in (j['ekAlanlar'] as List?) ?? const [])
        if (f is Map) ExamResultField.fromJson(f.cast<String, dynamic>()),
    ].where((f) => f.name.isNotEmpty && f.value.isNotEmpty).toList(),
    generalText: _text(j['genelAciklama']),
    hasReport: j['raporVar'] == true,
  );

  static num? _number(Object? v) => v is num ? v : (v is String ? num.tryParse(v) : null);

  final ExamResult exam;
  final String? typeName, typeText, note, generalText;
  final num? score;
  final int? rank, participantCount;
  final List<ExamResultField> fields;
  final bool hasReport;

  /// Sıra, katılımcı sayısıyla birlikte anlamlıdır ("120 katılımcı arasında 3.").
  bool get hasRank => rank != null && participantCount != null;

  /// Sonuç kutusu çizilir mi (tür, puan ya da sıra var).
  bool get hasOutcome => typeName != null || typeText != null || score != null || hasRank;
}

import 'program_application.dart';

/// Başvurunun özeti: onay ekranındaki seans kartı ve ödeme ekranının üstü. Boş alan çizilmez; çağıran bildiğini
/// verir (başvuru formu hepsini, sepet tesis/tarih/kişiyi, Başvurularım yalnız düz metni bilir).
class RegistrationSummary {
  const RegistrationSummary({
    required this.title,
    this.place = '',
    this.participant = '',
    this.forChild = false,
    this.forParent = false,
    this.period = '',
    this.startsOn,
    this.endsOn,
    this.group,
    this.sessionName = '',
    this.slotStart,
    this.details = '',
    this.months = '',
    this.waitlist = false,
  });

  /// Program adı ve tesis.
  final String title, place;

  /// Kimin için: ad soyad. [forChild] çocuğu adına; [forParent] veli eşliğinde velinin kendi kaydı.
  final String participant;
  final bool forChild, forParent;

  /// Dönem ("2026-2027 Kış Spor Okulları · 5. Dönem") ve programın tarihleri.
  final String period;
  final DateTime? startsOn, endsOn;

  /// Seçilen seans (grup): günler, saat, ders sayısı.
  final ApplicationGroup? group;

  /// Seans yalnız adıyla biliniyorsa (sepet kalemi `grupAdi`); [group] varken kullanılmaz.
  final String sessionName;

  /// Seans ekranında seçilen tek seansın başlangıcı (havuz günlük giriş, kort kiralama).
  final DateTime? slotStart;

  /// Yalnız düz metin bilindiğinde ayrıntı satırı (Başvurularım: "Tesis · tarih · saat · seans").
  final String details;

  /// Aidat ödemesinde ödenen aylar ("Kasım 2026, Aralık 2026").
  final String months;

  /// Kontenjan dolu, bekleme listesine yazılacak.
  final bool waitlist;

  /// Veli eşliğinde velinin kendi kaydı ayrıca ödenirken: aynı program, kişi veli ([name]).
  RegistrationSummary parentOf(String name) => RegistrationSummary(
    title: title,
    place: place,
    participant: name,
    forParent: true,
    period: period,
    startsOn: startsOn,
    endsOn: endsOn,
    group: group,
    sessionName: sessionName,
    slotStart: slotStart,
    details: details,
  );
}

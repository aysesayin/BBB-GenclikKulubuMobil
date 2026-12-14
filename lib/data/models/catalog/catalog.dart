import '../home/app_link.dart';

/// Tesiste işaretli hizmet (`GET tesisler/{id}/hizmetler` → `TesisHizmetiDto`). [link] görünür programı yoksa null;
/// tek programda o programın sayfası, birden çoğunda hizmete süzülmüş program listesi.
class PlaceOffering {
  const PlaceOffering({required this.id, required this.name, this.branchName, this.description, this.link});

  final String id;
  final String name;
  final String? branchName;
  final String? description;
  final AppLink? link;
}

/// Ders durumu (`DersDurumu`).
enum LessonStatus { planned, ongoing, completed, cancelled, unknown }

/// Programın ders oturumu (`GET programlar/{id}/dersler` → `DersDto`). Saatler yerel.
class ProgramLesson {
  const ProgramLesson({
    required this.id,
    required this.startsAt,
    required this.endsAt,
    this.status = LessonStatus.unknown,
    this.trainerId,
    this.note,
  });

  final String id;
  final DateTime startsAt;
  final DateTime endsAt;
  final LessonStatus status;
  final String? trainerId;
  final String? note;
}

/// Public eğitmen profili (`GET egitmenler/{id}` → `PublicEgitmenDto`). Ad public yanıtta yok; unvan gösterilir.
class TrainerProfile {
  const TrainerProfile({required this.id, this.title, this.bio, this.avatarUrl, this.expertise, this.rating = 0});

  final String id;
  final String? title;
  final String? bio;
  final String? avatarUrl;
  final String? expertise;

  /// 0 = henüz puan yok.
  final double rating;
}

/// Genel takvim günü (`GET takvim` → `TakvimGunuDto`).
class CalendarDay {
  const CalendarDay({required this.date, this.specialDayType, this.specialDayNote, this.sessions = const []});

  final DateTime date;

  /// Resmî tatil, bakım vb. (`ozelGunTipi`); null = olağan gün.
  final String? specialDayType;
  final String? specialDayNote;
  final List<CalendarSession> sessions;
}

/// Takvimdeki seans satırı (`TakvimSeansiDto`). [isEvent] etkinlik kategorisindeki program (detay ekranı açılır);
/// değilse seans ekranı.
class CalendarSession {
  const CalendarSession({
    required this.id,
    required this.programId,
    required this.programName,
    required this.startsAt,
    required this.endsAt,
    this.categoryName,
    this.tone = 'tile4',
    this.capacity = 0,
    this.remaining = 0,
    this.price = 0,
    this.status = '',
    this.sellable = false,
    this.waitlistOpen = false,
    this.isEvent = false,
  });

  final String id;
  final String programId;
  final String programName;
  final DateTime startsAt;
  final DateTime endsAt;
  final String? categoryName;

  /// Kategori adından türetilen palette tonu (`tile1`…`tile6`); panelin hex rengi kullanılmaz (yalnız palette).
  final String tone;
  final int capacity;
  final int remaining;
  final num price;

  /// `SeansDurumu` (ACIK, DOLU, BAKIM, TATIL, IPTAL…).
  final String status;
  final bool sellable;
  final bool waitlistOpen;
  final bool isEvent;
}

import '../../../../core/network/app_exception.dart';
import '../../../../data/models/events/event_detail.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../data/models/services/program_application.dart';

/// Başvuru ekranı nereden açıldı: seans ekranı (yer tut → sepet) ya da etkinlik detayı (yer tut + onayla).
enum ApplySource { session, event }

/// `/basvuru/:programId` rotasının `extra` parametresi.
class ApplicationFormArgs {
  const ApplicationFormArgs({
    required this.programId,
    this.source = ApplySource.session,
    this.participantId,
    this.sessionId,
    this.slotStart,
    this.slotEnd,
    this.groupId,
    this.price,
    this.waitlistMode = false,
  });

  final String programId;
  final ApplySource source;

  /// Program sayfasında (ya da seans ekranında) seçilen katılımcı; başvuru ekranı yeniden sormaz. null → kendisi.
  final String? participantId;

  /// Seçilen seans (canlıda yalnız SEANS modelinde gönderilir) ve başlangıcı / bitişi (hizmet özeti ve grubu bulmak için).
  final String? sessionId;
  final DateTime? slotStart, slotEnd;

  /// Program sayfasında seçilen grup.
  final String? groupId;

  /// Seçilen programın ya da seansın indirimsiz ücreti (₺, hizmet özeti); null → programın ücreti.
  final num? price;

  /// Kullanıcı "Bekleme listesine gir"e basarak geldi: bekleme kutusu işaretli gelir.
  final bool waitlistMode;
}

/// Ekranın verisi: program başvurusu + şu an sepetteki kalemler (tek kayıt uyarısı için).
class ApplicationFormData {
  const ApplicationFormData({required this.program, this.cartItems = const []});

  final ProgramApplication program;
  final List<CartItem> cartItems;
}

enum ApplyOutcomeKind { held, eventDone, failed }

class ApplyOutcome {
  const ApplyOutcome.held(this.hold) : kind = ApplyOutcomeKind.held, event = null, error = null;
  const ApplyOutcome.eventDone(this.event) : kind = ApplyOutcomeKind.eventDone, hold = null, error = null;
  const ApplyOutcome.failed(this.error) : kind = ApplyOutcomeKind.failed, hold = null, event = null;

  final ApplyOutcomeKind kind;
  final CartHold? hold;
  final EventApplyResult? event;
  final AppException? error;
}

/// Eksik bırakılan zorunlu bilgiler (gönder düğmesinin üstünde listelenir).
class ApplyMissing {
  const ApplyMissing({
    this.group = false,
    this.confirmation = false,
    this.fields = const [],
    this.consents = const [],
    this.declarations = const [],
    this.swim = false,
    this.waitlist = false,
    this.documents = const [],
  });

  final bool group, swim, waitlist;

  /// Hizmet özetinin "kontrol ettim" kutusu işaretlenmedi (site `kayit.ozet.onay`).
  final bool confirmation;

  /// Boş zorunlu alanların etiketleri, işaretlenmemiş zorunlu onayların, beyan bekleyen zorunlu şartların ve
  /// yüklenmemiş zorunlu istenen belgelerin adları.
  final List<String> fields, consents, declarations, documents;

  bool get isEmpty =>
      !group && !confirmation && !swim && !waitlist && fields.isEmpty && consents.isEmpty && declarations.isEmpty && documents.isEmpty;
}

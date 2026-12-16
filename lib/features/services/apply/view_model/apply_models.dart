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
    this.groupId,
    this.waitlistMode = false,
  });

  final String programId;
  final ApplySource source;

  /// Seans ekranında seçilen katılımcı (hazır seçili gelir).
  final String? participantId;

  /// Seçilen seans (canlıda yalnız SEANS modelinde gönderilir) ve başlangıcı (grubu önceden seçmek için).
  final String? sessionId;
  final DateTime? slotStart;

  /// Program sayfasında dokunulan grup (hazır seçili gelir).
  final String? groupId;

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
    this.fields = const [],
    this.consents = const [],
    this.declarations = const [],
    this.swim = false,
    this.waitlist = false,
    this.documents = const [],
  });

  final bool group, swim, waitlist;

  /// Boş zorunlu alanların etiketleri, işaretlenmemiş zorunlu onayların, beyan bekleyen zorunlu şartların ve
  /// yüklenmemiş zorunlu istenen belgelerin adları.
  final List<String> fields, consents, declarations, documents;

  bool get isEmpty =>
      !group && !swim && !waitlist && fields.isEmpty && consents.isEmpty && declarations.isEmpty && documents.isEmpty;
}

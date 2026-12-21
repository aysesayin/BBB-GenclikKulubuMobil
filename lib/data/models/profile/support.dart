import 'package:freezed_annotation/freezed_annotation.dart';

part 'support.freezed.dart';
part 'support.g.dart';

/// Destek konusu: panelden yönetilir, sitedeki destek formuyla aynı liste (`GET ticket-kategorileri`).
@immutable
class SupportCategory {
  const SupportCategory({required this.id, required this.name, this.description});

  factory SupportCategory.fromJson(Map<String, dynamic> j) => SupportCategory(
    id: '${j['id'] ?? ''}',
    name: '${j['name'] ?? ''}',
    description: j['description'] as String?,
  );

  final String id;
  final String name;
  final String? description;

  @override
  bool operator ==(Object other) =>
      other is SupportCategory && other.id == id && other.name == name && other.description == description;

  @override
  int get hashCode => Object.hash(id, name, description);
}

enum TicketStatus {
  @JsonValue('received')
  received,
  @JsonValue('inReview')
  inReview,
  @JsonValue('answered')
  answered,
  @JsonValue('closed')
  closed,
}

/// `GET /support/tickets` öğesi ("Taleplerim").
@freezed
abstract class SupportTicket with _$SupportTicket {
  const factory SupportTicket({
    required String id,
    required String number,
    required String subject,
    /// Konunun adı ([SupportCategory.name]); bilinmiyorsa boş.
    @Default('') String category,
    required DateTime createdAt,
    @JsonKey(unknownEnumValue: TicketStatus.received) @Default(TicketStatus.received) TicketStatus status,
  }) = _SupportTicket;

  factory SupportTicket.fromJson(Map<String, dynamic> json) => _$SupportTicketFromJson(json);
}

/// Talep yazışmasında mesajı yazan.
enum SupportAuthor { citizen, staff, system }

/// Talep yazışmasındaki tek mesaj (iç notlar sunucuda süzülür).
@immutable
class SupportMessage {
  const SupportMessage({required this.author, required this.text, required this.createdAt});

  factory SupportMessage.fromJson(Map<String, dynamic> j) => SupportMessage(
    author: SupportAuthor.values.asNameMap()['${j['author']}'] ?? SupportAuthor.staff,
    text: '${j['text'] ?? ''}',
    createdAt: DateTime.tryParse('${j['createdAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  final SupportAuthor author;
  final String text;
  final DateTime createdAt;
}

/// `GET /support/tickets/{id}`: talep, ilk açıklama ve yazışma.
@immutable
class SupportTicketDetail {
  const SupportTicketDetail({required this.ticket, this.description = '', this.messages = const []});

  factory SupportTicketDetail.fromJson(Map<String, dynamic> j) => SupportTicketDetail(
    ticket: SupportTicket.fromJson((j['ticket'] as Map).cast<String, dynamic>()),
    description: '${j['description'] ?? ''}',
    messages: [
      for (final m in (j['messages'] as List?) ?? const [])
        if (m is Map) SupportMessage.fromJson(m.cast<String, dynamic>()),
    ],
  );

  final SupportTicket ticket;
  final String description;
  final List<SupportMessage> messages;

  /// Kapanan talebe yanıt yazılamaz (canlı `ticket.kapali`); çözülene yazılabilir.
  bool get canReply => ticket.status != TicketStatus.closed;

  SupportTicketDetail withMessage(SupportMessage m) =>
      SupportTicketDetail(ticket: ticket, description: description, messages: [...messages, m]);
}

/// `GET /support/faq` öğesi (panelden yönetilir).
@freezed
abstract class FaqItem with _$FaqItem {
  /// [category]: kategori kodu (`icerik/sss` `kategori`); bilinmiyorsa null (SSS sayfasında başlıksız grupta).
  const factory FaqItem({required String id, required String question, required String answer, String? category}) = _FaqItem;

  factory FaqItem.fromJson(Map<String, dynamic> json) => _$FaqItemFromJson(json);
}

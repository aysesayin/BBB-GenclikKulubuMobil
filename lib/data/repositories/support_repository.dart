import '../../core/network/api_result.dart';
import '../models/profile/support.dart';
import '../services/support_service.dart';

abstract interface class SupportRepository {
  Future<ApiResult<List<SupportTicket>>> tickets();
  Future<ApiResult<List<FaqItem>>> faq();

  /// Formdaki konular (sitedeki destek formuyla aynı liste).
  Future<ApiResult<List<SupportCategory>>> categories();

  /// Talep detayı ve yazışma.
  Future<ApiResult<SupportTicketDetail>> ticket(String id);

  /// Talebe yanıt.
  Future<ApiResult<void>> reply(String id, String text);
  Future<ApiResult<SupportTicket>> submit({
    required String categoryId,
    required String subject,
    required String message,
    String? attachmentPath,
    String? attachmentName,
  });
}

class SupportRepositoryImpl implements SupportRepository {
  SupportRepositoryImpl(this._service);

  final SupportService _service;

  @override
  Future<ApiResult<List<SupportTicket>>> tickets() => _service.tickets();

  @override
  Future<ApiResult<List<FaqItem>>> faq() => _service.faq();

  @override
  Future<ApiResult<List<SupportCategory>>> categories() => _service.categories();

  @override
  Future<ApiResult<SupportTicketDetail>> ticket(String id) => _service.ticket(id);

  @override
  Future<ApiResult<void>> reply(String id, String text) => _service.reply(id, text);

  @override
  Future<ApiResult<SupportTicket>> submit({
    required String categoryId,
    required String subject,
    required String message,
    String? attachmentPath,
    String? attachmentName,
  }) => _service.submit(
    categoryId: categoryId,
    subject: subject,
    message: message,
    attachmentPath: attachmentPath,
    attachmentName: attachmentName,
  );
}

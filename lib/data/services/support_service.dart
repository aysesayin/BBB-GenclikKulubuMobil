import 'package:dio/dio.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/support.dart';

/// Destek uç noktaları: destek konuları, talep açma, taleplerim, SSS.
class SupportService {
  SupportService(this._client);

  final DioClient _client;

  Future<ApiResult<List<SupportTicket>>> tickets() =>
      _client.get(ApiEndpoints.support, parse: (d) => Json.list(d, SupportTicket.fromJson), cacheKey: 'support.tickets');

  /// Formdaki konu listesi (panelden yönetilir).
  Future<ApiResult<List<SupportCategory>>> categories() => _client.get(
    ApiEndpoints.supportCategories,
    parse: (d) => Json.list(d, SupportCategory.fromJson),
    cacheKey: 'support.categories',
  );

  /// Talep detayı: açıklama ve yazışma.
  Future<ApiResult<SupportTicketDetail>> ticket(String id) =>
      _client.get(ApiEndpoints.supportTicket(id), parse: (d) => SupportTicketDetail.fromJson(Json.map(d)));

  /// Talebe yanıt yazar.
  Future<ApiResult<void>> reply(String id, String text) =>
      _client.post(ApiEndpoints.supportTicketMessages(id), body: {'text': text}, parse: Json.ignore);

  Future<ApiResult<List<FaqItem>>> faq() =>
      _client.get(ApiEndpoints.faq, parse: (d) => Json.list(d, FaqItem.fromJson), cacheKey: 'support.faq');

  /// Talep açar: [categoryId] konu, [subject] başlık, [message] açıklama. Ek varsa çok parçalı, yoksa JSON gönderilir.
  Future<ApiResult<SupportTicket>> submit({
    required String categoryId,
    required String subject,
    required String message,
    String? attachmentPath,
    String? attachmentName,
  }) async {
    SupportTicket parse(Object? d) => SupportTicket.fromJson(Json.map(d));
    final fields = {'categoryId': categoryId, 'subject': subject, 'message': message};
    if (attachmentPath == null) return _client.post(ApiEndpoints.support, body: fields, parse: parse);
    final form = FormData.fromMap({...fields, 'attachment': await MultipartFile.fromFile(attachmentPath, filename: attachmentName)});
    return _client.upload(ApiEndpoints.support, form: form, parse: parse);
  }
}

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/support.dart';
import '../support_service.dart';
import 'live_document_uploader.dart';
import 'mappers/support_mappers.dart';

/// Canlı destek: `ticketlarim`, `ticket` (+ `ticket-kategorileri`), ek dosya `dosya/*` (varlık TICKET). SSS ucu yok.
class LiveSupportService extends SupportService {
  LiveSupportService(super.live, {LiveDocumentUploader? uploader}) : _live = live, _uploader = uploader ?? LiveDocumentUploader(live);

  final DioClient _live;
  final LiveDocumentUploader _uploader;

  @override
  Future<ApiResult<List<SupportTicket>>> tickets() async {
    final cats = await _categories();
    final types = SupportMappers.categoryTypes(cats.dataOrNull ?? const []);
    return _live.get(
      LiveEndpoints.tickets,
      parse: (d) => Json.list(d, (j) => SupportMappers.ticket(j, categoryTypes: types)),
      cacheKey: 'support.tickets',
    );
  }

  /// Canlıda SSS ucu yok → boş liste (ekran bölümü gizlenir). TODO(varsayım): `icerik/sayfa/sss` CMS sayfası alternatif.
  @override
  Future<ApiResult<List<FaqItem>>> faq() async => const Success([]);

  /// `POST ticket {kategoriId, konu, aciklama}`; mobil "tür" kategoriye, "konu" (topic) açıklamanın başına eşlenir.
  /// Ek varsa kayıt sonrası `dosya/yukle` (varlık TICKET, varlıkId=ticketId) ile bağlanır.
  @override
  Future<ApiResult<SupportTicket>> submit({
    required SupportType type,
    required String topic,
    required String message,
    String? attachmentPath,
    String? attachmentName,
  }) async {
    final cats = await _categories();
    if (cats case Failure(:final error)) return Failure(error);
    final rows = cats.dataOrNull!;
    final categoryId = SupportMappers.pickCategory(rows, type);
    if (categoryId == null) return const Failure(NotFoundException(code: 'ticket.kategori_yok'));

    final created = await _live.post(
      LiveEndpoints.ticketCreate,
      body: {'kategoriId': categoryId, 'konu': SupportMappers.subjectOf(message), 'aciklama': '[$topic] $message'},
      parse: (d) => SupportMappers.ticket(Json.map(d), categoryTypes: SupportMappers.categoryTypes(rows)),
    );
    if (created case Failure(:final error)) return Failure(error);
    final ticket = created.dataOrNull!;

    if (attachmentPath != null) {
      final up = await _uploader.upload(
        path: attachmentPath,
        fileName: attachmentName ?? attachmentPath.split(RegExp(r'[\\/]')).last,
        entityType: 'TICKET',
        entityId: ticket.id,
      );
      // Ek yüklenemese de kayıt açıldı: kullanıcıya talep gösterilir, hata yutulmaz ama akışı bozmaz.
      if (up case Failure(:final error)) return Failure(error, cached: ticket);
    }
    return Success(ticket);
  }

  Future<ApiResult<List<Map<String, dynamic>>>> _categories() =>
      _live.get(LiveEndpoints.ticketCategories, parse: (d) => Json.list(d, (j) => j), cacheKey: 'support.categories');
}

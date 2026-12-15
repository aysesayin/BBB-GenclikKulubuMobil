import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/content/site_content.dart';
import '../../models/profile/support.dart';
import '../support_service.dart';
import 'live_document_uploader.dart';
import 'mappers/site_content_mappers.dart';
import 'mappers/support_mappers.dart';

/// Canlı destek: `ticketlarim`, `ticket` (+ `ticket-kategorileri`), ek dosya `dosya/*` (varlık TICKET), SSS CMS'ten.
class LiveSupportService extends SupportService {
  LiveSupportService(super.live, {LiveDocumentUploader? uploader}) : _live = live, _uploader = uploader ?? LiveDocumentUploader(live);

  final DioClient _live;
  final LiveDocumentUploader _uploader;

  @override
  Future<ApiResult<List<SupportTicket>>> tickets() async {
    // Kategoriler ve talepler birbirini beklemez (bir gidiş dönüş); talepler ham okunup türle sonra eşlenir.
    final (cats, rows) = await (
      _categories(),
      _live.get(LiveEndpoints.tickets, parse: (d) => Json.list(d, (j) => j), cacheKey: 'support.tickets'),
    ).wait;
    final types = SupportMappers.categoryTypes(cats.dataOrNull ?? const []);
    return switch (rows) {
      Success(:final data, :final fromCache) => _parsed(() => [for (final j in data) SupportMappers.ticket(j, categoryTypes: types)], fromCache),
      Failure(:final error) => Failure(error),
    };
  }

  /// [DioClient] çözücüsünün yaptığını burada yapar: eşleme hatası [ParseException] olur.
  static ApiResult<T> _parsed<T>(T Function() map, bool fromCache) {
    try {
      return Success(map(), fromCache: fromCache);
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// `GET ticket/{id}` → `VatandasTicketDetayi {ozet, aciklama, mesajlar}` (iç notlar sunucuda süzülür).
  @override
  Future<ApiResult<SupportTicketDetail>> ticket(String id) async {
    final (cats, raw) = await (_categories(), _live.get(LiveEndpoints.ticket(id), parse: Json.map)).wait;
    final types = SupportMappers.categoryTypes(cats.dataOrNull ?? const []);
    return switch (raw) {
      Success(:final data, :final fromCache) => _parsed(() => SupportMappers.detail(data, categoryTypes: types), fromCache),
      Failure(:final error) => Failure(error),
    };
  }

  /// `POST ticket/{id}/mesaj {icerik}` → özet (detay yeniden okunur). Kapanmış talep 422 `ticket.kapali`.
  @override
  Future<ApiResult<void>> reply(String id, String text) =>
      _live.post(LiveEndpoints.ticketMessage(id), body: {'icerik': text.trim()}, parse: Json.ignore);

  /// SSS modülü: `GET icerik/sss?kategori=GENEL` (cevap temizlenmiş HTML; boş → bölüm gizli). Uç yoksa (eski sunucu)
  /// CMS `SSS` bloğu: önce `icerik/sayfa/sss`, yoksa anasayfa blokları.
  @override
  Future<ApiResult<List<FaqItem>>> faq() async {
    final sss = await _live.get(
      LiveEndpoints.faq,
      query: {'kategori': FaqCategory.general.code},
      parse: (d) => [for (final j in Json.list(d, (j) => j)) ?SiteContentMappers.faq(j)],
      cacheKey: 'support.sss',
    );
    if (sss is Success<List<FaqItem>>) return sss;
    final page = await _live.get(
      LiveEndpoints.page('sss'),
      parse: (d) => SupportMappers.faqFromBlocks(Json.map(d)),
      cacheKey: 'support.faq',
    );
    if (page.dataOrNull case final items? when items.isNotEmpty) return page;
    final home = await _live.get(
      LiveEndpoints.homeContent,
      parse: (d) => SupportMappers.faqFromBlocks(Json.map(d)),
      cacheKey: 'home.anasayfa',
    );
    return Success(home.dataOrNull ?? const []);
  }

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

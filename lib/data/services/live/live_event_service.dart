import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/events/event_detail.dart';
import '../../models/events/event_item.dart';
import '../event_service.dart';
import 'mappers/content_mappers.dart';

/// Canlı API etkinlikler: etkinlik = `tip == ETKINLIK` kategorili program (`kategoriTipi` geldiyse istemcide de süzülür,
/// kategori kimliği `kategoriId`'den; eski sunucuda ad eşlemesi). Liste `GET programlar?tip=ETKINLIK(&kategoriId)`,
/// detay `GET programlar/{id}` (`basvuruDurumu` → applicationStatus),
/// başvuru = sepete yer tut + onayla (`POST rezervasyon`, `POST rezervasyon/onayla`).
class LiveEventService extends EventService {
  LiveEventService(super.live) : _live = live;

  final DioClient _live;

  /// Tek sayfada en çok kayıt (sunucu üst sınırı 100).
  static const pageSize = 100;

  @override
  Future<ApiResult<EventFeed>> feed({required DateTime from, required DateTime to, String? categoryId}) async {
    final cats = await _categories();
    if (cats case Failure(:final error)) return Failure(error);
    final categories = cats.dataOrNull!;
    final idsByName = {for (final c in categories) c.label: c.id};

    final programs = await _live.get(
      LiveEndpoints.programs,
      query: {'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': pageSize, 'kategoriId': ?categoryId},
      parse: (d) => Json.list(d, (j) => j),
      cacheKey: 'events',
    );
    if (programs case Failure(:final error)) return Failure(error);

    final items =
        programs.dataOrNull!
            .where(ContentMappers.isEventProgram)
            .where((j) => ContentMappers.overlaps(j, from, to))
            .map((j) => ContentMappers.eventItem(j, categoryIds: idsByName))
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return Success(EventFeed(categories: categories, items: items));
  }

  Future<ApiResult<List<EventCategory>>> _categories() => _live.get(
    LiveEndpoints.categories,
    parse: (d) => Json.list(d, (j) => j).where(ContentMappers.isEventCategory).map(ContentMappers.category).toList(),
    cacheKey: 'events.categories',
  );

  @override
  Future<ApiResult<EventDetail>> detail(String id) =>
      _live.get(LiveEndpoints.program(id), parse: (d) => ContentMappers.eventDetail(Json.map(d)), cacheKey: 'event.$id');

  /// Yer tut → onayla. Onay sonucu `CheckoutSonucu.kalemler[].durum`:
  /// `TAMAMLANDI` → applied, `KONTENJAN_DOLDU` + `beklemeSirasi` → waitlisted, diğerleri → [ConflictException].
  ///
  /// TODO(varsayım): Mobil etkinlik ekranı beyan / başvuru formu / onay maddesi (`beyanlar`,
  /// `basvuruYanitlari`, `onayKabulleri`) toplamaz; program bunları zorunlu kılarsa sunucu 422 döner
  /// ve hata olduğu gibi iletilir. Ücretli etkinlikte `odemeBekliyor` → applied sayılır, ödeme
  /// `odeme/baslat` ile ayrı akışta.
  @override
  Future<ApiResult<EventApplyResult>> apply(String id, {required String idempotencyKey}) async {
    final hold = await _live.post(LiveEndpoints.cart, body: {'programId': id}, parse: Json.map);
    if (hold case Failure(:final error)) return Failure(error);
    final itemId = hold.dataOrNull?['kalemId']?.toString();

    final confirm = await _live.post(
      LiveEndpoints.cartConfirm,
      body: const {'beklemeyeDus': true, 'bakiyeKullan': false},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: Json.map,
    );
    if (confirm case Failure(:final error)) return Failure(error);
    return _applyResult(confirm.dataOrNull!, programId: id, itemId: itemId);
  }

  static ApiResult<EventApplyResult> _applyResult(Map<String, dynamic> r, {required String programId, String? itemId}) {
    final items = [
      for (final k in (r['kalemler'] as List?) ?? const [])
        if (k is Map) k.cast<String, dynamic>(),
    ];
    Map<String, dynamic>? item;
    for (final k in items) {
      if (k['kalemId']?.toString() == itemId || k['programId']?.toString() == programId) item = k;
    }
    item ??= items.isEmpty ? null : items.first;
    if (item == null) {
      return (r['tamamlananSayisi'] as num? ?? 0) > 0
          ? const Success(EventApplyResult())
          : const Failure(ConflictException(code: 'rezervasyon.kalem_yok'));
    }
    final status = item['durum']?.toString().toUpperCase() ?? '';
    final message = item['mesaj']?.toString();
    if (status == 'TAMAMLANDI') return Success(EventApplyResult(status: 'applied', message: message));
    if (status == 'KONTENJAN_DOLDU' && item['beklemeSirasi'] != null) {
      return Success(EventApplyResult(status: 'waitlisted', message: message));
    }
    return Failure(ConflictException(serverMessage: message, code: 'rezervasyon.${status.toLowerCase()}'));
  }
}

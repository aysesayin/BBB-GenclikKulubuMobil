import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/events/event_detail.dart';
import '../../models/events/event_item.dart';
import '../../models/services/program_application.dart';
import '../event_service.dart';
import 'live_cart_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/services_mappers.dart';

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

  /// [id] program kimliği (GUID) ya da CMS bağlantısından gelen adres adı (`/programlar/{slug}` → `programlar/slug/{slug}`).
  @override
  Future<ApiResult<EventDetail>> detail(String id) => _live.get(
    _guid.hasMatch(id) ? LiveEndpoints.program(id) : LiveEndpoints.programBySlug(id),
    parse: (d) => ContentMappers.eventDetail(Json.map(d)),
    cacheKey: 'event.$id',
  );

  static final _guid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  /// Sepeti boşalt → yer tut (başvuru ekranının topladığı grup, form, onay ve beyanlarla) → onayla.
  /// Onay sonucu `CheckoutSonucu.kalemler[].durum`: `TAMAMLANDI` → applied, `KONTENJAN_DOLDU` + `beklemeSirasi` →
  /// waitlisted, diğerleri → [ConflictException].
  ///
  /// - Sepette başka kalem bırakılmaz: sunucu onayda sepetteki her kalemi kesinleştirir (tek kayıt kuralı).
  /// - `beklemeyeDus` yalnız kullanıcı bekleme listesini açıkça onayladıysa true.
  /// - Onay başarısızsa tutulan kalem bırakılır; sepette asılı kalmaz, yeniden denemede 409 alınmaz.
  /// - Ücretli etkinlikte kalem `TAMAMLANDI` + `odemeBekliyor` döner: yer geçici bloke edilir, sonuç `paymentPending`
  ///   ve `registrationId` (kayıt) ile döner; ödemeyi başvuru ekranı hemen başlatır (`odeme/baslat`).
  @override
  Future<ApiResult<EventApplyResult>> apply(ApplicationSubmission s, {required String idempotencyKey}) async {
    final released = await _releaseCart();
    if (released case Failure(:final error)) return Failure(error);
    final me = await _live.get(LiveEndpoints.profile, parse: Json.map);
    final body = LiveCartService.buildHoldBody(s, selfId: me.dataOrNull?['id'] as String?);
    final hold = await _live.post(LiveEndpoints.cart, body: body, parse: Json.map);
    if (hold case Failure(:final error)) return Failure(error);
    final itemId = hold.dataOrNull?['kalemId']?.toString();

    final confirm = await _live.post(
      LiveEndpoints.cartConfirm,
      body: {'beklemeyeDus': s.waitlistConsent, 'bakiyeKullan': false},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: Json.map,
    );
    if (confirm case Failure(:final error)) {
      if (itemId != null && itemId.isNotEmpty) await _live.delete(LiveEndpoints.cartItem(itemId), parse: Json.ignore);
      return Failure(error);
    }
    return _applyResult(confirm.dataOrNull!, programId: s.programId, itemId: itemId);
  }

  /// Açık sepet yoksa (404) boş sayılır.
  Future<ApiResult<void>> _releaseCart() async {
    final cart = await _live.get(LiveEndpoints.cart, parse: Json.map);
    if (cart case Failure(:final error)) return error is NotFoundException ? const Success(null) : Failure(error);
    for (final k in LiveJson.maps(cart.dataOrNull?['kalemler'])) {
      final r = await _live.delete(LiveEndpoints.cartItem(LiveJson.str(k, 'id')), parse: Json.ignore);
      if (r case Failure(:final error)) return Failure(error);
    }
    return const Success(null);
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
    if (status == 'TAMAMLANDI') {
      final kayitId = item['kayitId']?.toString() ?? '';
      if (item['odemeBekliyor'] == true && kayitId.isNotEmpty) {
        return Success(EventApplyResult(status: 'paymentPending', registrationId: kayitId, message: message));
      }
      return Success(EventApplyResult(status: 'applied', message: message));
    }
    if (status == 'KONTENJAN_DOLDU' && item['beklemeSirasi'] != null) {
      return Success(EventApplyResult(status: 'waitlisted', message: message));
    }
    return Failure(ConflictException(serverMessage: message, code: 'rezervasyon.${status.toLowerCase()}'));
  }
}

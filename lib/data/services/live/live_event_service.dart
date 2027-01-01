import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/server_time.dart';
import '../../models/events/event_detail.dart';
import '../../models/events/event_item.dart';
import '../../models/services/application.dart';
import '../../models/services/program_application.dart';
import '../event_service.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı API etkinlikler: etkinlik = `tip == ETKINLIK` kategorili program (`kategoriTipi` geldiyse istemcide de süzülür,
/// kategori kimliği `kategoriId`'den; eski sunucuda ad eşlemesi). Liste `GET programlar?tip=ETKINLIK(&kategoriId)`,
/// detay `GET programlar/{id}` (`basvuruDurumu` → applicationStatus; alan sunucuda yoksa oturum açıkken
/// `kayitlarim`'daki etkin kayıttan), başvuru = sepete yer tut + onayla (`POST rezervasyon`, `POST rezervasyon/onayla`).
class LiveEventService extends EventService {
  LiveEventService(super.live, {bool Function()? isAuthenticated})
    : _live = live,
      _isAuthenticated = isAuthenticated ?? _no;

  final DioClient _live;
  final bool Function() _isAuthenticated;

  static bool _no() => false;

  /// Tek sayfada en çok kayıt (sunucu üst sınırı 100).
  static const pageSize = 100;

  @override
  Future<ApiResult<EventFeed>> feed({required DateTime from, required DateTime to, String? categoryId}) async {
    // Kategoriler ve programlar birbirini beklemez (bir gidiş dönüş).
    final (cats, programs) = await (
      _categories(),
      _live.get(
        LiveEndpoints.programs,
        query: {'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': pageSize, 'kategoriId': ?categoryId},
        parse: (d) => Json.list(d, (j) => j),
        cacheKey: 'events',
      ),
    ).wait;
    if (cats case Failure(:final error)) return Failure(error);
    final categories = cats.dataOrNull!;
    final idsByName = {for (final c in categories) c.label: c.id};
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
  Future<ApiResult<EventDetail>> detail(String id) async {
    // Kayıt listesi detayı beklemez: program kimliği (GUID) belliyse ikisi aynı anda istenir (iki tur yerine tek tur).
    final early = _guid.hasMatch(id) && _isAuthenticated() ? _myStatus(id) : null;
    final r = await _live.get(
      _guid.hasMatch(id) ? LiveEndpoints.program(id) : LiveEndpoints.programBySlug(id),
      parse: (d) => ContentMappers.eventDetail(ContentMappers.programBySlug(Json.map(d))),
      cacheKey: 'event.$id',
    );
    final d = r.dataOrNull;
    if (d == null || d.hasApplied || d.isWaitlisted || !_isAuthenticated()) return r;
    final mine = await (early != null && d.id == id ? early : _myStatus(d.id));
    return mine == null ? r : Success(d.copyWith(applicationStatus: mine));
  }

  /// `ProgramDetayDto`'da başvuru durumu yok (MOBIL_EKSIKLER D6): kullanıcının bu programdaki etkin kaydı
  /// `kayitlarim`'dan okunur (Başvurularım ve profil sayaçlarıyla aynı önbellek). Bekleme listesi → `waitlisted`,
  /// onaylı / ödeme bekleyen / belge incelemede → `applied`; liste alınamazsa sunucunun verdiği durum kalır.
  Future<String?> _myStatus(String programId) async {
    final regs = await _live.get(
      LiveEndpoints.registrations,
      parse: (d) => LiveJson.maps(d is Map ? d['kayitlar'] : d),
      cacheKey: 'live.kayitlarim',
    );
    String? found;
    for (final j in regs.dataOrNull ?? const <Map<String, dynamic>>[]) {
      if (LiveJson.str(j, 'programId') != programId) continue;
      switch (ApplicationMappers.status(LiveJson.str(j, 'durum'), LiveJson.str(j, 'odemeDurumu'))) {
        case ApplicationStatus.approved || ApplicationStatus.pendingPayment || ApplicationStatus.documentReview:
          return 'applied';
        case ApplicationStatus.waitlist:
          found = 'waitlisted';
        default:
      }
    }
    return found;
  }

  static final _guid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  /// Sepeti boşalt → yer tut (başvuru ekranının topladığı grup, form, onay ve beyanlarla) → onayla.
  /// Onay sonucu `CheckoutSonucu.kalemler[].durum`: `TAMAMLANDI` → applied, `KONTENJAN_DOLDU` + `beklemeSirasi` →
  /// waitlisted, diğerleri → [ConflictException].
  ///
  /// - Sepette başka kalem bırakılmaz: sunucu onayda sepetteki her kalemi kesinleştirir (tek kayıt kuralı).
  /// - `beklemeyeDus` yalnız kullanıcı bekleme listesini açıkça onayladıysa true.
  /// - Onay kesin reddedilirse (4xx) tutulan kalem bırakılır; sepette asılı kalmaz, yeniden denemede 409 alınmaz.
  ///   Sonuç belirsizse (zaman aşımı, bağlantı hatası, 5xx, 503) kalem kalır: onay sunucuda sürüyor olabilir; yer
  ///   süre dolunca boşalır. [idempotencyKey] her denemede yeni olmalı (her çağrı yeniden yer tutar); önceki denemenin
  ///   anahtarıyla gelen 409 `idempotency.isleniyor` o denemenin onayıdır, bu kalemi işlemez: kalem bırakılır.
  /// - Ücretli etkinlikte kalem `TAMAMLANDI` + `odemeBekliyor` döner: yer geçici bloke edilir, sonuç `paymentPending`
  ///   ve `registrationId` (kayıt) ile döner; ödemeyi başvuru ekranı hemen başlatır (`odeme/baslat`).
  @override
  Future<ApiResult<EventApplyResult>> apply(ApplicationSubmission s, {required String idempotencyKey}) async {
    final released = await _releaseCart();
    if (released case Failure(:final error)) return Failure(error);
    final me = await _live.get(LiveEndpoints.profile, parse: Json.map);
    final body = CartMappers.holdBody(s, selfId: me.dataOrNull?['id'] as String?);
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
      // Yalnız kesin retten sonra silinir: zaman aşımında ya da 5xx'te onay sunucuda sürüyor olabilir; silmek onu
      // bozar, yer süre dolunca boşalır.
      final rejected = switch (error) {
        NotFoundException() || ConflictException() || ValidationException() => true,
        UnauthorizedException() || ForbiddenException() || RateLimitException() => true,
        _ => false,
      };
      if (rejected && itemId != null && itemId.isNotEmpty) {
        await _live.delete(LiveEndpoints.cartItem(itemId), parse: Json.ignore);
      }
      return Failure(error);
    }
    return _applyResult(confirm.dataOrNull!, programId: s.programId, itemId: itemId);
  }

  /// Açık sepet yoksa (404) boş sayılır. Veli eşliğinde bir kalem silinince sunucu grubun kalanını da siler:
  /// sonraki kalemin 404'ü "zaten bırakıldı" demektir.
  Future<ApiResult<void>> _releaseCart() async {
    final cart = await _live.get(LiveEndpoints.cart, parse: Json.map);
    if (cart case Failure(:final error)) return error is NotFoundException ? const Success(null) : Failure(error);
    for (final k in LiveJson.maps(cart.dataOrNull?['kalemler'])) {
      final r = await _live.delete(LiveEndpoints.cartItem(LiveJson.str(k, 'id')), parse: Json.ignore);
      if (r case Failure(:final error) when error is! NotFoundException) return Failure(error);
    }
    return const Success(null);
  }

  static ApiResult<EventApplyResult> _applyResult(Map<String, dynamic> r, {required String programId, String? itemId}) {
    final items = [
      for (final k in (r['kalemler'] as List?) ?? const [])
        if (k is Map) k.cast<String, dynamic>(),
    ];
    // Kişinin kendi kalemi: yer tutmadaki kalem kimliği; yoksa programın veli kalemi olmayan kalemi. Veli eşliğinde
    // velinin kendi kalemi de aynı programdadır: ona düşülseydi çocuğun ödemesi hiç başlamazdı.
    final item =
        items.where((k) => itemId != null && itemId.isNotEmpty && k['kalemId']?.toString() == itemId).firstOrNull ??
        items.where((k) => k['programId']?.toString() == programId && k['veliKalemi'] != true).firstOrNull ??
        items.firstOrNull;
    if (item == null) {
      return (r['tamamlananSayisi'] as num? ?? 0) > 0
          ? const Success(EventApplyResult())
          : const Failure(ConflictException(code: 'rezervasyon.kalem_yok'));
    }
    final status = item['durum']?.toString().toUpperCase() ?? '';
    final message = item['mesaj']?.toString();
    if (status == 'TAMAMLANDI') {
      // Ödeme bekleyen kayıtlar: önce kendi kaydı, sonra veli eşliğinde velinin kaydı; her biri ayrı ödenir.
      final group = item['eslikGrubuId'];
      final own = [item, ...items.where((k) => !identical(k, item) && group != null && k['eslikGrubuId'] == group)];
      // Belge incelemesindeki kayıt ödeme beklemez; ödemesi belgeler uygun bulununca açılır.
      final review = CartMappers.documentReview(own);
      final unpaid = [
        for (final k in own)
          if (k['odemeBekliyor'] == true && (k['kayitId']?.toString() ?? '').isNotEmpty) k,
      ];
      if (unpaid.isNotEmpty) {
        final pending = [for (final k in unpaid) k['kayitId'].toString()];
        // Son ödeme anı: kayıtlardan en erken biten (sunucu biri ödenmezse grubu birlikte iptal eder).
        final payBy = unpaid.map((k) => parseAn(k['rezervasyonBitis'])).nonNulls.fold<DateTime?>(
          null,
          (a, b) => a == null || b.isBefore(a) ? b : a,
        );
        return Success(
          EventApplyResult(
            status: 'paymentPending',
            registrationId: pending.first,
            moreRegistrationIds: pending.sublist(1),
            message: message,
            payBy: payBy,
            documentReview: review.any,
            paymentAfterReview: review.paid,
          ),
        );
      }
      return Success(
        EventApplyResult(status: 'applied', message: message, documentReview: review.any, paymentAfterReview: review.paid),
      );
    }
    if (status == 'KONTENJAN_DOLDU' && item['beklemeSirasi'] != null) {
      return Success(EventApplyResult(status: 'waitlisted', message: message));
    }
    return Failure(ConflictException(serverMessage: message, code: 'rezervasyon.${status.toLowerCase()}'));
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../storage/cache_store.dart';
import 'api_endpoints.dart';
import 'api_result.dart';
import 'app_exception.dart';

typedef JsonParser<T> = T Function(Object? data);

/// Dio sarmalayıcı: standart zarfı çözer, hatayı [AppException]'a çevirir,
/// isteğe bağlı olarak yanıtı çevrimdışı kullanım için önbelleğe yazar.
///
/// Zarf: `{ "success": bool, "data": ..., "message": string, "errors": [], "meta": {page,pageSize,total} }`
///
/// **Kişiye göre önbellek:** [cacheOwner] oturumdaki kişinin kimliğini verir; saklanan yanıtların anahtarı kişiye göre
/// ayrılır (`api.u.<kimlik>.<anahtar>`, misafirde `api.<anahtar>`). Yanıt kişiye göre değişebilir (personele özel
/// program, mobil-program-kayit §7): bir kişinin listesi misafire ya da başka kişiye önbellekten çizilmez.
class DioClient {
  DioClient({required Dio dio, required CacheStore cache, this.envelope = true, String? Function()? cacheOwner})
    : _dio = dio,
      _cache = cache,
      _cacheOwner = cacheOwner;

  final Dio _dio;
  final CacheStore _cache;
  final String? Function()? _cacheOwner;

  /// false → canlı API: gövde doğrudan veridir, zarf yoktur. Sayfalı yanıt
  /// `{kayitlar, sayfa, boyut, toplamKayit}` ise [PageMeta] otomatik türetilir.
  final bool envelope;

  Dio get raw => _dio;

  static BaseOptions baseOptions() => BaseOptions(
    baseUrl: ApiConfig.baseUrl,
    connectTimeout: ApiConfig.connectTimeout,
    receiveTimeout: ApiConfig.receiveTimeout,
    contentType: Headers.jsonContentType,
    responseType: ResponseType.json,
  );

  /// [cacheKey] verilirse başarılı yanıt saklanır; ağ hatasında saklı veri
  /// `Success(fromCache: true)` olarak döner. Anahtar [cacheQuery] ile (verilmezse [query] ile) kurulur: konum gibi
  /// her istekte değişen parametreler anahtarın dışında kalabilsin.
  /// [onHeaders]: başarılı ağ yanıtının başlıkları, [parse]'tan önce (önbellekten dönüşte çağrılmaz).
  Future<ApiResult<T>> get<T>(
    String path, {
    required JsonParser<T> parse,
    Map<String, dynamic>? query,
    String? cacheKey,
    Map<String, dynamic>? cacheQuery,
    CancelToken? cancelToken,
    Map<String, String>? headers,
    void Function(Headers headers)? onHeaders,
  }) => _send(
    () => cancelToken == null && (headers == null || headers.isEmpty)
        ? _sharedGet(path, query)
        : _dio.get<Object?>(path, queryParameters: query, cancelToken: cancelToken, options: Options(headers: headers)),
    parse: parse,
    cacheKey: cacheKey == null ? null : _key(cacheKey, cacheQuery ?? query),
    onHeaders: onHeaders,
  );

  /// Dosya yanıtı (PDF): bellekte döner, önbelleğe yazılmaz. Hata gövdesi de bayt gelir; kodu okunabilsin diye JSON'a
  /// çözülür.
  Future<ApiResult<Uint8List>> getBytes(String path) => _send(
    () async {
      try {
        return await _dio.get<Object?>(path, options: Options(responseType: ResponseType.bytes));
      } on DioException catch (e) {
        if (e.response?.data case final List<int> bytes) {
          try {
            e.response!.data = jsonDecode(utf8.decode(bytes));
          } on FormatException {
            e.response!.data = null; // JSON olmayan hata gövdesi
          }
        }
        rethrow;
      }
    },
    parse: (d) => Uint8List.fromList(d! as List<int>),
  );

  /// Süren GET'ler (yol + sorgu). Aynı anda açılan ekran parçaları aynı ucu ister (profil ve istatistik `profil`'i,
  /// hikâyeler ve haber bölümü `haberler`'i): ikinci istek ağa çıkmaz, ilkinin yanıtını paylaşır; her çağıran yanıtı
  /// kendi çözücüsüyle okur. Yanıt gelince kayıt silinir (önbellek değil, yalnız eş zamanlı istekler birleşir).
  final _inFlight = <String, Future<Response<Object?>>>{};

  /// [forgetInFlight] her çağrıldığında artar; anahtarın parçası.
  static int _epoch = 0;

  /// Oturum (kişi) ya da arayüz dili değişince: o ana dek başlamış GET'lere yeni istek katılmaz. Çıkıştan önce giden
  /// istek eski jetonla, dil değişiminden önceki istek eski `Accept-Language`'la gitti; yanıtı yeni duruma verilmez.
  static void forgetInFlight() => _epoch++;

  Future<Response<Object?>> _sharedGet(String path, Map<String, dynamic>? query) {
    final key = '$_epoch|${_key(path, query)}';
    // Gövdeli kapanış şart: `=> _inFlight.remove(key)` silinen Future'ı (bu isteğin kendisini) döndürür ve
    // whenComplete onu bekleyip kilitlenirdi.
    return _inFlight[key] ??= _dio.get<Object?>(path, queryParameters: query).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  /// [receiveTimeout]: yanıtı uzun süren uç için (verilmezse [ApiConfig.receiveTimeout]).
  Future<ApiResult<T>> post<T>(
    String path, {
    required JsonParser<T> parse,
    Object? body,
    Map<String, dynamic>? query,
    Map<String, String>? headers,
    Duration? receiveTimeout,
    void Function(Headers headers)? onHeaders,
  }) => _send(
    () => _dio.post<Object?>(
      path,
      data: body,
      queryParameters: query,
      options: Options(headers: headers, receiveTimeout: receiveTimeout),
    ),
    parse: parse,
    onHeaders: onHeaders,
  );

  Future<ApiResult<T>> put<T>(String path, {required JsonParser<T> parse, Object? body, Map<String, dynamic>? query, Map<String, String>? headers}) =>
      _send(() => _dio.put<Object?>(path, data: body, queryParameters: query, options: Options(headers: headers)), parse: parse);

  Future<ApiResult<T>> delete<T>(String path, {required JsonParser<T> parse, Object? body, Map<String, String>? headers}) =>
      _send(() => _dio.delete<Object?>(path, data: body, options: Options(headers: headers)), parse: parse);

  /// Çoklu parça (belge / fotoğraf yükleme).
  Future<ApiResult<T>> upload<T>(String path, {required JsonParser<T> parse, required FormData form}) =>
      _send(() => _dio.post<Object?>(path, data: form), parse: parse);

  Future<ApiResult<T>> _send<T>(
    Future<Response<Object?>> Function() call, {
    required JsonParser<T> parse,
    String? cacheKey,
    void Function(Headers headers)? onHeaders,
  }) async {
    // Önbellek temizlendiyse (çıkış) bu isteğin yanıtı önceki kişinindir, diske yazılmaz.
    final epoch = _cache.apiEpoch;
    void store(Object? data) {
      // Önbelleğe yazma beklenmez: ekran yanıtı hemen alır (bkz. CacheStore.putApi).
      if (cacheKey != null && epoch == _cache.apiEpoch) unawaited(_cache.putApi(cacheKey, data));
    }

    try {
      final res = await call();
      onHeaders?.call(res.headers);
      final body = res.data;
      if (!envelope) {
        final data = body is String && body.isEmpty ? null : body;
        store(data);
        return Success(parse(data), meta: data is Map<String, dynamic> ? PageMeta.fromLive(data) : null);
      }
      final env = body is Map<String, dynamic> ? body : <String, dynamic>{'success': true, 'data': body};
      if (env['success'] == false) {
        return Failure(ServerException(serverMessage: env['message'] as String?, statusCode: res.statusCode));
      }
      final data = env['data'];
      final meta = env['meta'];
      store(data);
      return Success(parse(data), meta: meta is Map<String, dynamic> ? PageMeta.fromJson(meta) : null);
    } on DioException catch (e) {
      final error = AppException.fromDio(e);
      if (error is NetworkException && cacheKey != null) {
        final cached = await _readCacheAsync<T>(cacheKey, parse);
        if (cached != null) return Success(cached, fromCache: true);
      }
      return Failure(error);
    } on AppException catch (e) {
      return Failure(e);
    } on Object catch (e) {
      // Model/parse hataları: TypeError, FormatException, CheckedFromJsonException …
      return Failure(ParseException(e));
    }
  }

  /// [get]'in aynı [cacheKey] ve [query] ile sakladığı son başarılı yanıt; yoksa ya da çözülemezse null. Ağa çıkmaz:
  /// ekran yanıtı beklerken iskelet yerine bunu çizer, yanıt gelince tazeler.
  T? cached<T>(String cacheKey, {required JsonParser<T> parse, Map<String, dynamic>? query}) => _readCache(_key(cacheKey, query), parse);

  T? _readCache<T>(String key, JsonParser<T> parse) {
    final raw = _cache.readApi(key);
    if (raw == null) return null;
    try {
      return parse(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  /// Ağ hatasında saklı yanıt: diskten eşzamansız okunur, büyükse ayrı isolate'te çözülür.
  Future<T?> _readCacheAsync<T>(String key, JsonParser<T> parse) async {
    final raw = await _cache.readApiAsync(key);
    if (raw == null) return null;
    try {
      return parse(raw.length >= _isolateChars ? await _decodeOff(raw) : jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  /// Dio'nun kendi eşiğiyle aynı (50 KB üstü yanıtı ayrı isolate'te çözer).
  static const _isolateChars = 50 * 1024;

  // Statik: kapanış `this`'i (Dio, HttpClient) yakalayıp isolate'e gönderilemez hale gelmesin.
  static Future<Object?> _decodeOff(String raw) => Isolate.run(() => jsonDecode(raw));

  String _key(String base, Map<String, dynamic>? query) {
    final owner = _cacheOwner?.call();
    final scope = owner == null || owner.isEmpty ? 'api.' : 'api.u.$owner.';
    if (query == null || query.isEmpty) return '$scope$base';
    final parts = query.entries.map((e) => '${e.key}=${e.value}').toList()..sort();
    return '$scope$base?${parts.join('&')}';
  }
}

/// Yardımcı çözücüler.
abstract final class Json {
  static Map<String, dynamic> map(Object? data) => (data as Map).cast<String, dynamic>();

  static List<T> list<T>(Object? data, T Function(Map<String, dynamic> j) f) {
    // Zarflı: `{items:[…]}`; canlı sayfalı: `{kayitlar:[…]}`; düz dizi.
    final source = data is Map ? (data['items'] ?? data['kayitlar'] ?? const []) : (data ?? const []);
    return (source as List).map((e) => f((e as Map).cast<String, dynamic>())).toList();
  }

  static void ignore(Object? _) {}
}

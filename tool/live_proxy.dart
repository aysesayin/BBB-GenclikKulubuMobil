// Canlı API için yerel CORS proxy'si — yalnız web geliştirmesi içindir.
//
// genclik.bursa.bel.tr tarayıcıdan başka kökenli isteklere izin vermez (CORS yok). Bu betik localhost'ta dinler,
// `/api/v1/**` isteklerini olduğu gibi canlı sunucuya iletir ve yanıta CORS başlıklarını ekler:
//
//   dart run tool/live_proxy.dart                 → http://localhost:8091/api/v1 → https://genclik.bursa.bel.tr/api/v1
//   dart run tool/live_proxy.dart --port 9000
//
// Uygulama: flutter run -d web-server --dart-define=BACKEND=live --dart-define=LIVE_API_BASE=http://localhost:8091/api/v1
//
// Güvenlik: yalnız 127.0.0.1'e bağlanır, yalnız sabit canlı adrese ve yalnız `/api/v1/` yoluna iletir (açık proxy
// değildir); CORS izni yalnız localhost kökenlerine verilir. Gövde ve jetonlar kaydedilmez; günlükte yalnız
// yöntem, yol, durum ve süre yazılır.
import 'dart:async';
import 'dart:io';

const _upstream = 'https://genclik.bursa.bel.tr';
const _apiPrefix = '/api/v1/';
const _defaultPort = 8091;

/// İletilmeyecek başlıklar: bağlantıya özgü olanlar ve tarayıcı kökenini taşıyanlar (sunucu kökeni yadırgamasın).
const _skipRequest = {'host', 'origin', 'referer', 'connection', 'keep-alive', 'transfer-encoding', 'upgrade', 'content-length', 'accept-encoding'};
const _skipResponse = {'connection', 'keep-alive', 'transfer-encoding', 'content-length', 'content-encoding', 'access-control-allow-origin',
  'access-control-allow-credentials', 'access-control-allow-methods', 'access-control-allow-headers', 'access-control-expose-headers'};

Future<void> main(List<String> args) async {
  final i = args.indexOf('--port');
  final port = i >= 0 && i + 1 < args.length ? int.tryParse(args[i + 1]) ?? _defaultPort : _defaultPort;
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..autoUncompress = true;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  server.defaultResponseHeaders.clear(); // güvenlik başlıkları canlı sunucudan gelir; ikilenmesin.
  stdout.writeln('Canlı API proxy: http://localhost:$port$_apiPrefix → $_upstream$_apiPrefix (Ctrl+C ile durdur)');
  await for (final req in server) {
    unawaited(_handle(req, client).catchError((Object e) => stderr.writeln('Hata: $e')));
  }
}

Future<void> _handle(HttpRequest req, HttpClient client) async {
  final res = req.response;
  final origin = req.headers.value('origin');
  _cors(res, origin, req.headers.value('access-control-request-headers'));

  if (req.method == 'OPTIONS') {
    res.statusCode = HttpStatus.noContent;
    return res.close();
  }
  if (!req.uri.path.startsWith(_apiPrefix)) {
    res.statusCode = HttpStatus.notFound;
    res.headers.contentType = ContentType.text; // utf-8
    res.write('Yalnız $_apiPrefix iletilir.');
    return res.close();
  }

  final watch = Stopwatch()..start();
  final target = Uri.parse(_upstream).replace(path: req.uri.path, query: req.uri.hasQuery ? req.uri.query : null);
  try {
    final up = await client.openUrl(req.method, target);
    up.followRedirects = false;
    req.headers.forEach((name, values) {
      if (_skipRequest.contains(name.toLowerCase())) return;
      for (final v in values) {
        up.headers.add(name, v);
      }
    });
    await up.addStream(req);
    final upRes = await up.close();

    res.statusCode = upRes.statusCode;
    upRes.headers.forEach((name, values) {
      if (_skipResponse.contains(name.toLowerCase())) return;
      for (final v in values) {
        res.headers.add(name, v);
      }
    });
    await res.addStream(upRes);
    stdout.writeln('${req.method} ${req.uri.path} → ${upRes.statusCode} (${watch.elapsedMilliseconds} ms)');
  } on Object catch (e) {
    res.statusCode = HttpStatus.badGateway;
    res.headers.contentType = ContentType.json;
    res.write('{"title":"Canlı API\'ye ulaşılamadı.","status":502,"kod":"proxy.ulasilamadi"}');
    stderr.writeln('${req.method} ${req.uri.path} → 502 ($e)');
  }
  await res.close();
}

/// CORS izni yalnız localhost / 127.0.0.1 kökenlerine (web-server geliştirme sunucusu) verilir.
void _cors(HttpResponse res, String? origin, String? requestedHeaders) {
  final host = origin == null ? null : Uri.tryParse(origin)?.host;
  if (host != 'localhost' && host != '127.0.0.1') return;
  res.headers
    ..set('access-control-allow-origin', origin!)
    ..set('vary', 'Origin')
    ..set('access-control-allow-methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS')
    ..set('access-control-allow-headers', requestedHeaders ?? 'authorization, content-type, accept, accept-language, idempotency-key')
    ..set('access-control-expose-headers', '*')
    ..set('access-control-max-age', '600');
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../network/api_endpoints.dart';
import 'crash_reporter.dart';

/// Yakalanmamış hataları kendi sunucumuza bildirir (`POST client-hatalari`, panelde Sistem logları; site de aynı ucu
/// kullanır). Üçüncü taraf servis yok, veri yurt dışına çıkmaz.
///
/// Bildirim anonimdir (oturum jetonu gönderilmez); adreslerin sorgu metni, e-posta, telefon ve T.C. kimlik no ağa
/// çıkmadan silinir. Uygulama açık kaldıkça aynı hata bir kez, en çok [maxReports] hata gider. Gönderilemezse sessiz:
/// bildirim yeni hata üretmez. Yol, sürüm ve satır dışında cihaz bilgisi yalnız işletim sisteminin adıdır.
class LiveCrashReporter implements CrashReporter {
  LiveCrashReporter({required Dio dio, this.page, Future<String> Function()? version, String? os})
    : _dio = dio,
      _version = version ?? _platformVersion,
      _os = os ?? _osName();

  static const maxReports = 10;
  static const maxMessage = 500;
  static const maxStack = 2000;
  static const maxPath = 300;

  final Dio _dio;

  /// Açık sayfanın yolu; yönlendirici kurulunca GenclikApp verir.
  String Function()? page;
  final Future<String> Function() _version;
  final String _os;
  final _sent = <int>{};

  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false, String? reason}) async {
    if (_isNetwork(error)) return;
    try {
      final body = await _body(error, stack, fatal: fatal, reason: reason);
      if (body == null || _sent.length >= maxReports || !_sent.add(_signature(body))) return;
      await _dio.post<void>(LiveEndpoints.clientErrors, data: body);
    } on Object {
      // Çevrimdışı, sınır (429) ya da eski sunucu (400): bildirim düşer.
    }
  }

  Future<Map<String, Object?>?> _body(Object error, StackTrace? stack, {required bool fatal, String? reason}) async {
    final text = [if ((reason ?? '').isNotEmpty) reason!, '$error'].join(': ').trim();
    if (text.isEmpty) return null;
    final trace = stack == null ? '' : compactStack('$stack');
    final frame = appFrame(trace);
    final version = await _version().catchError((Object _) => '');
    return {
      // `flutter`: çizim sırasında yakalanan; `dart`: çerçevenin dışında kalan (uygulamayı düşürebilecek) hata.
      'tur': fatal ? 'dart' : 'flutter',
      'mesaj': mask(text, maxMessage),
      'kaynak': frame?.$1,
      'sayfa': _currentPage(),
      'satir': frame?.$2,
      'sutun': frame?.$3,
      'stack': trace.isEmpty ? null : mask(trace, maxStack),
      'uygulama': 'mobil',
      'surum': RegExp(r'^[0-9A-Za-z.+-]{1,40}$').hasMatch(version) ? version : null,
      'isletimSistemi': _os,
    };
  }

  String? _currentPage() {
    try {
      return pagePath(page?.call());
    } on Object {
      return null; // Yönlendirici daha hazır değil.
    }
  }

  /// Bağlantı kopması ve yüklenemeyen görsel uygulama hatası değildir (site de yalnız betik hatalarını bildirir).
  static bool _isNetwork(Object e) => e is DioException || e is TimeoutException || _networkTypes.hasMatch('${e.runtimeType} $e');
  static final _networkTypes = RegExp(r'^\W*(SocketException|HandshakeException|HttpException|ClientException|NetworkImageLoadException)|HTTP request failed');

  static int _signature(Map<String, Object?> b) => Object.hash(b['tur'], b['mesaj'], b['kaynak'], b['satir']);

  static final _url = RegExp(r'''(https?://[^\s?#'"()<>]+)[?#][^\s'"()<>]*''');
  static final _email = RegExp(r'[\w.%+-]{1,64}@[\w-]{1,63}(?:\.[\w-]{1,63}){1,5}');
  static final _phone = RegExp(r'(?<!\d)(?:\+?90|0)?[\s-]?5\d{2}(?:[\s-]?\d){7}(?!\d)');
  static final _nationalId = RegExp(r'(?<!\d)[1-9]\d{10}(?!\d)');

  /// Kişisel veri ve adres sorgusu atılmış, [limit] karaktere kısaltılmış metin (site `maskele`; sunucu da maskeler).
  static String mask(String text, int limit) {
    final clean = text
        .replaceAllMapped(_url, (m) => m[1]!)
        .replaceAll(_email, '***@***')
        .replaceAll(_phone, '***')
        .replaceAll(_nationalId, '***');
    return clean.length <= limit ? clean : clean.substring(0, limit);
  }

  /// Yığının işe yarayan satırları: sürüm paketinde (kod adları gizli) `build_id` ve adres satırları kalır, yığın
  /// `build/symbols` ile çözülür; süslü başlık ve boş satırlar atılır.
  static String compactStack(String stack) => [
    for (final line in stack.split('\n'))
      if (line.trim().isNotEmpty && !line.startsWith('***') && !line.startsWith('pid:') && !line.startsWith('isolate_'))
        line.trim().replaceAll(RegExp(r'\s{2,}'), ' '),
  ].join('\n');

  static final _frame = RegExp(r'package:bbb_genclik_kulubu_app/([^\s:()]+)(?::(\d+))?(?::(\d+))?');

  /// Yığındaki ilk uygulama satırı: (`/lib/…dart`, satır, sütun); gizli adlı yığında null.
  static (String, int?, int?)? appFrame(String stack) {
    final m = _frame.firstMatch(stack);
    if (m == null) return null;
    final path = '/lib/${m[1]}';
    return path.length > maxPath ? null : (path, int.tryParse(m[2] ?? ''), int.tryParse(m[3] ?? ''));
  }

  /// Yoldaki kayıt kimlikleri (GUID, numara) ve davet kodu: bildirim anonimdir, kimlikten kişiye ulaşılabilir (ör.
  /// `/profil/cocuk/<kimlik>`).
  static final _pathId = RegExp(r'(?<=/)([0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}|\d+)(?=/|$)|(?<=^/davet/)[^/]+', caseSensitive: false);

  /// Sayfa yolu: sorgusuz, `/` ile başlayan, boşluksuz, kimlikler `:id`; uymuyorsa null.
  static String? pagePath(String? location) {
    if (location == null) return null;
    final path = location.split(RegExp('[?#]')).first;
    final ok = path.startsWith('/') && !path.startsWith('//') && path.length <= maxPath && !path.contains(RegExp(r'\s'));
    return ok ? path.replaceAll(_pathId, ':id') : null;
  }

  static Future<String> _platformVersion() async {
    final i = await PackageInfo.fromPlatform();
    return i.buildNumber.isEmpty ? i.version : '${i.version}+${i.buildNumber}';
  }

  static String _osName() => switch (defaultTargetPlatform) {
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    _ => 'Diger',
  };
}

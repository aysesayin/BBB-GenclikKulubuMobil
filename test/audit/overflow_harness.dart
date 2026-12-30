// Taşma denetimi düzeneği: uygulamayı gerçek DI + mock arka uç + gerçek yönlendiriciyle açar, verilen rotayı
// dar ekranda ve büyük yazıyla çizer, kaydırılabilir alanları sonuna kadar kaydırır ve şunları dosya:satır ile raporlar:
// - RenderFlex (Row/Column) taşmaları (sarı-siyah şerit),
// - dikeyde kesilen metin (sabit yükseklikli kutuya sığmayan satırlar),
// - "…" olmadan kesilen metin (maxLines / softWrap:false ile kırpılan).
//
// Yavaştır; varsayılan `flutter test` koşusunda atlanır. Çalıştırmak için:
//   flutter test test/audit --dart-define=TASMA_DENETIMI=true
// Rapor satırları `TASMA ` önekiyle yazılır; ayrıntılar build/tasma_denetimi/ altına düşer.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/router/app_router.dart';
import 'package:bbb_genclik_kulubu_app/core/services/connectivity_service.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_color_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/theme_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/app_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/tour/app_tour.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `--dart-define=TASMA_DENETIMI=true` verilmezse denetim testleri atlanır.
const auditEnabled = bool.fromEnvironment('TASMA_DENETIMI');

/// `--dart-define=TASMA_HIZLI=true`: yalnız en zorlu iki boyut (hızlı yeniden deneme için).
const _quick = bool.fromEnvironment('TASMA_HIZLI');

/// `--dart-define=TASMA_DIL=de`: ekranlar bu dilde çizilir (uzun çeviriler; `ar` sağdan sola). Varsayılan Türkçe.
const _lang = String.fromEnvironment('TASMA_DIL', defaultValue: 'tr');

const _dpr = 3.0;

class AuditVariant {
  const AuditVariant(this.name, this.size, {this.scale = 1.0, this.easy = false, this.top = 24, this.keyboard = 0});

  final String name;
  final Size size;

  /// Sistem yazı ölçeği; uygulama 2.0'da keser (AppMediaScope, WCAG 1.4.4).
  final double scale;

  /// Kolay Mod: sistem ölçeği × 1.2, 1.2–2.0 arasında.
  final bool easy;

  /// Durum çubuğu yüksekliği.
  final double top;

  /// Açık klavye yüksekliği (0 = kapalı).
  final double keyboard;
}

const _allVariants = <AuditVariant>[
  AuditVariant('320x568 yazı1.0', Size(320, 568), top: 20),
  AuditVariant('320x568 yazı1.35', Size(320, 568), scale: 1.35, top: 20),
  AuditVariant('320x568 kolay1.62', Size(320, 568), scale: 1.35, easy: true, top: 20),
  AuditVariant('360x640 yazı1.0', Size(360, 640)),
  AuditVariant('360x640 yazı1.35', Size(360, 640), scale: 1.35),
  AuditVariant('360x640 kolay1.62', Size(360, 640), scale: 1.35, easy: true),
  ..._wcagVariants,
];

/// WCAG 2.2 AA: yazı %200 (1.4.4) ve yatay ekran (1.3.4).
const _wcagVariants = <AuditVariant>[
  AuditVariant('360x640 yazı2.0', Size(360, 640), scale: 2.0),
  AuditVariant('640x360 yatay', Size(640, 360), top: 0),
];

const _quickVariants = <AuditVariant>[
  AuditVariant('320x568 yazı1.35', Size(320, 568), scale: 1.35, top: 20),
  AuditVariant('360x640 kolay1.62', Size(360, 640), scale: 1.35, easy: true),
];

/// `--dart-define=TASMA_WCAG=true`: yalnız WCAG boyutları (yazı %200, yatay).
const _wcagOnly = bool.fromEnvironment('TASMA_WCAG');

List<AuditVariant> get auditVariants => _wcagOnly ? _wcagVariants : (_quick ? _quickVariants : _allVariants);

/// Metin alanı olan sayfalarda ayrıca açık klavyeyle.
const keyboardVariants = <AuditVariant>[
  AuditVariant('360x640 yazı1.0 klavye', Size(360, 640), keyboard: 280),
  AuditVariant('360x640 yazı1.35 klavye', Size(360, 640), scale: 1.35, keyboard: 280),
];

class AuditRoute {
  const AuditRoute(this.path, {this.extra});

  final String path;
  final Object? extra;
}

/// Tüm denetim dosyalarında ortak kurulum. [signedIn] false → misafir.
Future<void> setUpAudit({bool signedIn = true}) async {
  // Tanıtım turu ekranların üstünü örtmesin (kendi testi: test/features/tour).
  SharedPreferences.setMockInitialValues({AppTour.storeKey: true});
  FlutterSecureStorage.setMockInitialValues({});
  PackageInfo.setMockInitialValues(
    appName: 'Gençlik Kulübü',
    packageName: 'tr.bel.bursa.genclik',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  ApiConfig.backend = ApiBackend.mock;
  ApiConfig.useMock = true;
  ApiConfig.mockLatency = const Duration(milliseconds: 300);
  for (final code in LocaleController.supported) {
    await initializeDateFormatting(code);
  }
  DateFormat.useNativeDigitsByDefaultFor('ar', false);
  await _loadFonts();
  await setupLocator();
  await sl<LocaleController>().setCode(_lang);
  final session = sl<SessionController>();
  await session.restore();
  await session.markOnboardingSeen();
  await session.markPermissionsShown();
  if (signedIn) {
    await session.signIn(
      accessToken: 'mock-access',
      refreshToken: 'mock-refresh',
      user: const SessionUser(id: 'usr-demo', firstName: 'Ayşe', lastName: 'Su'),
    );
  } else {
    session.continueAsGuest();
  }
}

/// Gerçek yazı tipleri: test yazı tipi (kare glifler) hem daha geniş hem daha alçaktır; ölçümler tasarımdaki gibi olsun.
Future<void> _loadFonts() async {
  final byFamily = <String, List<File>>{};
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.ttf') && !name.endsWith('.otf')) continue;
    (byFamily[name.split('-').first] ??= []).add(f);
  }
  for (final e in byFamily.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
  }
}

/// app.dart'taki GenclikApp ile aynı kabuk (yazı ölçeği sınırı ve Kolay Mod dahil); yönlendirici dışarıdan verilir.
class AuditApp extends StatelessWidget {
  const AuditApp(this.router, {super.key, this.themeMode = ThemeMode.light});

  final GoRouter router;

  /// Erişilebilirlik denetimi açık ve koyu temada çizer (a11y_guidelines_test.dart).
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sl<SessionController>()),
          ChangeNotifierProvider<ThemeController>.value(value: sl<ThemeController>()),
          ChangeNotifierProvider<ThemeColorController>.value(value: sl<ThemeColorController>()),
          ChangeNotifierProvider<UiPrefsController>.value(value: sl<UiPrefsController>()),
          ChangeNotifierProvider<LocaleController>.value(value: sl<LocaleController>()),
          // ignore: deprecated_member_use
          ValueListenableProvider<bool>.value(value: sl<ConnectivityService>().online),
          Provider<AppRepository>.value(value: sl<AppRepository>()),
        ],
        child: Builder(
          builder: (context) => MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: themeMode,
            routerConfig: router,
            locale: context.select<LocaleController, Locale>((l) => l.locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) => AppMediaScope(child: child ?? const SizedBox.shrink()),
          ),
        ),
      );
}

class _Finding {
  _Finding(this.kind, this.where, this.detail);

  final String kind;
  final String where;
  final String detail;
  final Set<String> variants = {};
  double maxPx = 0;
}

final _loc = RegExp(r'file:///\S+?\.dart:\d+:\d+');

String _short(String uri) => uri.replaceFirstMapped(RegExp(r'^file:///.*?/(lib|test)/'), (m) => '${m[1]}/');

final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Satır sonu iki harfin arasına düşüyorsa (sözcük ortadan bölünmüş, ör. "Havuzla|r") o sözcüğü döndürür.
/// Alan, sözcüğün tamamına yetmeyecek kadar dar demektir; taşma şeridi çıkmadığı için ayrıca aranır.
final _cjk = RegExp(r'[\u2E80-\u9FFF\uF900-\uFAFF\uFF00-\uFFEF]');

String? _brokenWord(RenderParagraph p) {
  if (!p.softWrap) return null;
  final text = p.text.toPlainText(includeSemanticsLabels: false);
  if (text.length < 2) return null;
  double? prevY;
  for (var i = 0; i < text.length; i++) {
    final y = p.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dy;
    // Çincede satır her harfte bölünür: bulgu değildir.
    final cjk = i > 0 && (_cjk.hasMatch(text[i - 1]) || _cjk.hasMatch(text[i]));
    if (prevY != null && y > prevY + 1 && !cjk && _letter.hasMatch(text[i - 1]) && _letter.hasMatch(text[i])) {
      var s = i - 1, e = i;
      while (s > 0 && _letter.hasMatch(text[s - 1])) {
        s--;
      }
      while (e < text.length - 1 && _letter.hasMatch(text[e + 1])) {
        e++;
      }
      return '${text.substring(s, i)}|${text.substring(i, e + 1)}';
    }
    prevY = y;
  }
  return null;
}

String _sanitize(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');

/// Bir rotayı tüm boyutlarda çizer ve bulguları raporlar.
Future<void> auditRoute(WidgetTester tester, AuditRoute route) async {
  final findings = <String, _Finding>{};
  final others = <String, Set<String>>{};
  final fullErrors = <String, String>{};
  var variant = auditVariants.first;

  void add(String kind, String where, String detail, double px) {
    final f = findings.putIfAbsent('$kind|$where|$detail', () => _Finding(kind, where, detail));
    f.variants.add(variant.name);
    f.maxPx = math.max(f.maxPx, px);
  }

  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    final first = text.split('\n').first.trim();
    if (first.contains('overflowed by')) {
      final full = details.toString();
      final i = full.indexOf('relevant error-causing widget');
      final m = _loc.firstMatch(i >= 0 ? full.substring(i) : full);
      final where = m == null ? '?' : _short(m.group(0)!);
      final px = double.tryParse(RegExp(r'overflowed by ([\d.]+)').firstMatch(first)?.group(1) ?? '') ?? 0;
      final side = RegExp(r'on the (\w+)').firstMatch(first)?.group(1) ?? '';
      final type = RegExp(r'A (\w+) overflowed').firstMatch(first)?.group(1) ?? 'Render';
      add('TAŞMA', where, '$type → $side', px);
      fullErrors.putIfAbsent(where, () => full);
    } else {
      final lib = details.library ?? '';
      (others['[$lib] ${first.length > 160 ? first.substring(0, 160) : first}'] ??= {}).add(variant.name);
    }
  };

  void scanText() {
    for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
      if (!p.attached || !p.hasSize || p.debugNeedsLayout) continue;
      final size = p.size;
      final text = p.textSize;
      final dh = text.height - size.height;
      final dw = text.width - size.width;
      final plain = p.text.toPlainText().replaceAll('\n', ' ');
      final label = plain.length > 40 ? '${plain.substring(0, 40)}…' : plain;
      if (dh > 1) {
        add('METİN-DİKEY', _where(p), '"$label"', dh);
      } else if (dw > 1 && p.overflow != TextOverflow.ellipsis && p.overflow != TextOverflow.fade) {
        add('METİN-YATAY', _where(p), '"$label"', dw);
      } else if (p.didExceedMaxLines && p.overflow == TextOverflow.clip) {
        add('METİN-KESİK', _where(p), '"$label" (maxLines ${p.maxLines}, … yok)', 0);
      } else if (_brokenWord(p) case final word?) {
        add('METİN-BÖLÜNMÜŞ', _where(p), '"$word" (sözcük ortasından alt satıra)', 0);
      }
    }
  }

  var hasField = false;
  try {
    for (final v in auditVariants) {
      variant = v;
      hasField = await _runVariant(tester, route, v, scanText) || hasField;
    }
    if (hasField && !_wcagOnly) {
      for (final v in keyboardVariants) {
        variant = v;
        await _runVariant(tester, route, v, scanText);
      }
    }
  } finally {
    FlutterError.onError = previous;
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await sl<UiPrefsController>().setEasyMode(false);
  }

  final out = Directory('build/tasma_denetimi')..createSync(recursive: true);
  final name = _sanitize(route.path);
  final buf = StringBuffer();
  for (final f in findings.values) {
    final line = jsonEncode({
      'route': route.path,
      'kind': f.kind,
      'where': f.where,
      'detail': f.detail,
      'px': double.parse(f.maxPx.toStringAsFixed(1)),
      'variants': f.variants.toList(),
    });
    buf.writeln(line);
    // ignore: avoid_print
    print('TASMA $line');
  }
  for (final e in others.entries) {
    final line = jsonEncode({'route': route.path, 'kind': 'DİĞER', 'detail': e.key, 'variants': e.value.toList()});
    buf.writeln(line);
    // ignore: avoid_print
    print('TASMA $line');
  }
  File('${out.path}/$name.jsonl').writeAsStringSync(buf.toString());
  if (fullErrors.isNotEmpty) {
    File('${out.path}/$name.errors.txt').writeAsStringSync(
      fullErrors.entries.map((e) => '##### ${e.key}\n${e.value}\n').join('\n'),
    );
  }
  // ignore: avoid_print
  print('TASMA_OZET ${route.path}: ${findings.length} bulgu, ${others.length} başka hata');
}

Future<bool> _runVariant(WidgetTester tester, AuditRoute route, AuditVariant v, void Function() scanText) async {
  tester.view
    ..physicalSize = v.size * _dpr
    ..devicePixelRatio = _dpr
    ..padding = FakeViewPadding(top: v.top * _dpr)
    ..viewPadding = FakeViewPadding(top: v.top * _dpr)
    ..viewInsets = FakeViewPadding(bottom: v.keyboard * _dpr);
  tester.platformDispatcher.textScaleFactorTestValue = v.scale;
  await sl<UiPrefsController>().setEasyMode(v.easy);

  final router = createRouter(sl<SessionController>())..go(route.path, extra: route.extra);
  await tester.pumpWidget(AuditApp(router));
  await tester.pump();
  scanText(); // yükleniyor (iskelet)
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  scanText(); // içerik
  await _scrollAll(tester, scanText);
  final hasField = find.byType(EditableText).evaluate().isNotEmpty;

  await tester.pumpWidget(const SizedBox.shrink());
  router.dispose();
  await tester.pump(const Duration(seconds: 30));
  return hasField;
}

String _where(RenderObject ro) {
  final creator = ro.debugCreator;
  if (creator is DebugCreator) {
    final nodes = debugTransformDebugCreator(<DiagnosticsNode>[DiagnosticsDebugCreator(creator)]);
    final s = nodes.map((n) => n.toStringDeep()).join(' ');
    final m = _loc.firstMatch(s);
    if (m != null) return _short(m.group(0)!);
  }
  return ro.runtimeType.toString();
}

List<ScrollableState> _scrollables(WidgetTester tester) =>
    tester.stateList<ScrollableState>(find.byType(Scrollable)).toList();

/// Tüm kaydırılabilir alanları adım adım sonuna kadar kaydırır (tembel kurulan öğeler de çizilsin);
/// dikey listedeki yatay şeritler (karusel) her adımda ayrıca kaydırılır.
Future<void> _scrollAll(WidgetTester tester, void Function() scan) async {
  final seen = <ScrollPosition>{};

  Future<void> drive(ScrollableState s, int depth) async {
    if (!s.mounted) return;
    final ScrollPosition p;
    try {
      p = s.position;
    } on Object {
      return;
    }
    if (seen.contains(p) || !p.hasContentDimensions || !p.hasPixels || !p.hasViewportDimension) return;
    seen.add(p);
    var guard = 0;
    while (s.mounted && p.pixels < p.maxScrollExtent - 1 && guard++ < 25) {
      p.jumpTo(math.min(p.pixels + math.max(p.viewportDimension * .8, 40), p.maxScrollExtent));
      await tester.pump(const Duration(milliseconds: 50));
      scan();
      if (depth == 0) {
        for (final c in _scrollables(tester)) {
          if (!c.mounted) continue;
          try {
            if (c.position.axis != p.axis) await drive(c, depth + 1);
          } on Object {
            // konumu henüz yok
          }
        }
      }
    }
  }

  for (var round = 0; round < 2; round++) {
    for (final s in _scrollables(tester)) {
      await drive(s, 0);
    }
  }
}

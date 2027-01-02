// Kod üretimi: ARB parçalarını birleştirir, mock JSON'ları koda gömer, gen-l10n'i ve (istenirse) build_runner çalıştırır.
//
//   dart run tool/codegen.dart          → yalnız l10n
//   dart run tool/codegen.dart --build  → l10n + freezed/json_serializable
//
// Her özellik kendi metinlerini lib/l10n/parts/<ozellik>_<dil>.arb dosyalarına yazar (tr, en, ar, de, ru, zh); bu
// betik hepsini lib/l10n/arb/app_<dil>.arb'a birleştirir. Eksik çeviri uyarı verir, ekranda Türkçesi görünür.
// Aynı anda birden çok çalıştırmaya karşı .dart_tool/codegen.lock ile kilitlenir.
import 'dart:convert';
import 'dart:io';

// Dosya yalnız veri içerir (Flutter'a bağlı değildir); yalnız üretimde kullanılır.
// ignore: implementation_imports
import 'package:flutter_localizations/src/l10n/generated_date_localizations.dart' as flutter_dates;

const _locales = ['tr', 'en', 'ar', 'de', 'ru', 'zh'];
final _lock = File('.dart_tool/codegen.lock');

/// gen-l10n'in ara çıktısı; uygulamaya girmez, [_compactL10n] bundan üretir.
const _genL10n = '.dart_tool/gen_l10n';

Future<void> main(List<String> args) async {
  await _acquire();
  try {
    _merge();
    _mockData();
    _stripArt();
    _dateData();
    // l10n.yaml bilerek yok: o dosya varken her flutter run/build çıktıyı yeniden yazıyor ve
    // eşzamanlı komutlarda lib/l10n/generated boş kalabiliyordu. Ayarlar burada.
    await _run(_flutter, [
      'gen-l10n',
      '--arb-dir=lib/l10n/arb',
      '--template-arb-file=app_tr.arb',
      '--output-localization-file=app_localizations.dart',
      '--output-class=AppLocalizations',
      '--output-dir=$_genL10n',
      '--no-nullable-getter',
    ]);
    if (exitCode == 0) _compactL10n();
    if (args.contains('--build')) {
      await _run(Platform.resolvedExecutable, ['run', 'build_runner', 'build', '--delete-conflicting-outputs']);
    }
  } finally {
    if (_lock.existsSync()) _lock.deleteSync();
  }
}

void _merge() {
  final parts = Directory('lib/l10n/parts');
  for (final loc in _locales) {
    final merged = <String, Object?>{'@@locale': loc};
    final owners = <String, String>{};
    final files = parts.listSync().whereType<File>().where((f) => f.path.endsWith('_$loc.arb')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final json = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      for (final e in json.entries) {
        if (e.key.startsWith('@@')) continue;
        final prev = owners[e.key];
        if (prev != null) {
          stderr.writeln('HATA: "${e.key}" anahtarı hem $prev hem ${f.path} içinde.');
          exitCode = 1;
          continue;
        }
        owners[e.key] = f.path;
        merged[e.key] = e.value;
      }
    }
    final out = File('lib/l10n/arb/app_$loc.arb')..createSync(recursive: true);
    out.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(merged)}\n');
    stdout.writeln('l10n: ${files.length} parça → ${out.path} (${owners.length} anahtar)');
  }
  _checkMissing();
}

/// assets/mock/*.json → lib/core/network/interceptors/mock_data.g.dart (yol → boşluksuz JSON metni). Mock yanıtlar
/// uygulama paketine asset olarak girmez: MockInterceptor haritayı yalnız mock ya da geliştirme / test derlemesinde
/// kullanır, canlı release derlemesinde derleyici haritayı hiç almaz. Bozuk JSON üretimi hatayla bitirir.
void _mockData() {
  final files = Directory('assets/mock').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  String literal(String s) => jsonEncode(s).replaceAll(r'$', r'\$');
  final out = StringBuffer()
    ..writeln('// Üretildi: dart run tool/codegen.dart (kaynak assets/mock/*.json); elle düzenlemeyin.')
    ..writeln('// ignore_for_file: type=lint')
    ..writeln()
    ..writeln('/// Mock yanıtları: `assets/mock/<dosya>` → JSON metni (bkz. MockInterceptor).')
    ..writeln('const mockData = <String, String>{');
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    try {
      out.writeln('  ${literal('assets/mock/$name')}: ${literal(jsonEncode(jsonDecode(f.readAsStringSync())))},');
    } on FormatException catch (e) {
      stderr.writeln('HATA: assets/mock/$name geçerli JSON değil: ${e.message}');
      exitCode = 1;
    }
  }
  out.writeln('};');
  File('lib/core/network/interceptors/mock_data.g.dart').writeAsStringSync(out.toString());
  stdout.writeln('mock: ${files.length} dosya → lib/core/network/interceptors/mock_data.g.dart');
}

/// Kutlama şeridinin çizim verisi: web reposunun ürettiği belge (`docs/entegrasyon/mobil-tema-seridi-susler.md`) aynen
/// tool/theme_strip/ altına kopyalanır, JSON bloğu lib/features/theme_strip/data/strip_art_data.g.dart'a gömülür (ilk karede
/// hazır olsun diye asset değil). Çizimde kullanılmayan denetim alanları atılır; test belgenin kendisini okur.
///
/// Ad bilerek `strip_art.g.dart` değil: build_runner `strip_art.dart`'ın `.g.dart` çıktısını kendisinin sayıp siler.
void _stripArt() {
  final doc = File('tool/theme_strip/mobil-tema-seridi-susler.md').readAsStringSync();
  final block = RegExp(r'```json\s*([\s\S]*?)```').firstMatch(doc);
  if (block == null) throw StateError('Şerit çizim verisinde JSON bloğu yok.');
  final data = jsonDecode(block[1]!) as Map<String, Object?>;
  (data['mahya']! as Map<String, Object?>).remove('harfler');
  data['temalar'] = {
    for (final t in (data['temalar']! as List<Object?>).cast<Map<String, Object?>>()) t['kod']! as String: t['renkler'],
  };
  final literal = jsonEncode(jsonEncode(data)).replaceAll(r'$', r'\$');
  File('lib/features/theme_strip/data/strip_art_data.g.dart').writeAsStringSync(
    '// Üretildi: dart run tool/codegen.dart (kaynak tool/theme_strip/); elle düzenlemeyin.\n'
    '// ignore_for_file: type=lint\n\n'
    '/// Şerit süslerinin çizim verisi (JSON; bkz. StripArt).\n'
    'const stripArtJson = $literal;\n',
  );
}

/// Flutter'ın yaklaşık 80 dillik tarih verisinden yalnız uygulamanın dilleri → lib/l10n/generated/date_data.dart
/// (bkz. lib/l10n/flutter_texts.dart).
void _dateData() {
  String literal(Object? v) => jsonEncode(v).replaceAll(r'$', r'\$');
  final out = StringBuffer()
    ..writeln('// Üretildi: dart run tool/codegen.dart (kaynak flutter_localizations); elle düzenlemeyin.')
    ..writeln('// ignore_for_file: type=lint')
    ..writeln()
    ..writeln('/// Dil kodu → tarih adları (`DateSymbols.deserializeFromMap`) ve kalıpları.')
    ..writeln('const dateData = <String, (Map<String, Object?>, Map<String, String>)>{');
  for (final loc in _locales) {
    final symbols = flutter_dates.dateSymbols[loc]!.serializeToMap();
    out.writeln("  '$loc': (${literal(symbols)}, ${literal(flutter_dates.datePatterns[loc])}),");
  }
  out.writeln('};');
  File('lib/l10n/generated/date_data.dart')
    ..createSync(recursive: true)
    ..writeAsStringSync(out.toString());
}

/// Tek tırnaklı Dart metninde bir bayt (okunan karakterler olduğu gibi).
String _literalByte(int b) => switch (b) {
  0x24 || 0x27 || 0x5C => '\\${String.fromCharCode(b)}',
  >= 0x20 && < 0x7F => String.fromCharCode(b),
  _ => '\\x${b.toRadixString(16).padLeft(2, '0')}',
};

/// Metin işlevi çağrıldığı yere gömülür: 3.700 ayrı işlev pakette yer tutmaz (açılmış kod −0,26 MB).
const _inline = "@pragma('vm:prefer-inline')";

/// gen-l10n her metin için her dile ayrı işlev yazar: 6 dilde ~22.000 işlev pakette metinlerin kendisinden çok yer tutar.
/// Burada işlevler (adlar, parametreler, belge yorumları gen-l10n'in) tek sınıfta kalır; metinler dil başına tek tablo olur
/// (`app_localizations_texts.dart`), değerli metinleri `formatMessage` doldurur. ARB geçerliliğini gen-l10n denetler.
void _compactL10n() {
  Map<String, Object?> arb(String loc) =>
      jsonDecode(File('lib/l10n/arb/app_$loc.arb').readAsStringSync()) as Map<String, Object?>;
  final arbs = {for (final loc in _locales) loc: arb(loc)};
  final keys = <String>[];
  final names = <String, int>{}; // parametre adları listesi → sıra (aynı liste tekrar yazılmaz)
  final getter = RegExp(r'^  String get (\w+);$');
  final method = RegExp(r'^  String (\w+)\((.+)\);$');
  final out = StringBuffer();
  for (final line in File('$_genL10n/app_localizations.dart').readAsLinesSync()) {
    if (line.startsWith('import ')) {
      if (line.contains("'app_localizations_")) continue;
      out.writeln(line);
      if (line.contains('package:intl/')) {
        out.writeln("\nimport '../message_format.dart';\nimport 'app_localizations_texts.dart';");
      }
    } else if (line.startsWith('abstract class AppLocalizations ')) {
      out.writeln('class AppLocalizations {');
    } else if (line.startsWith('  AppLocalizations(String locale) :')) {
      out
        ..writeln('  AppLocalizations(String locale)')
        ..writeln('    : localeName = intl.Intl.canonicalizedLocale(locale),')
        ..writeln('      _texts = _tables[locale] ??= unpackTexts(localizedTexts[locale]!);')
        ..writeln()
        ..writeln('  /// Dil → metinler; dil ilk kez açılırken ayrılır.')
        ..writeln('  static final _tables = <String, List<String>>{};')
        ..writeln('  final List<String> _texts;')
        ..writeln()
        ..writeln('  String _f(int i, List<String> names, List<Object> args) => formatMessage(_texts[i], names, args, localeName);');
    } else if (getter.firstMatch(line) case final m?) {
      out.writeln('  $_inline\n  String get ${m[1]} => _texts[${keys.length}];');
      keys.add(m[1]!);
    } else if (method.firstMatch(line) case final m?) {
      final args = [for (final p in m[2]!.split(',')) p.trim().split(' ').last];
      final list = names.putIfAbsent(args.map((a) => "'$a'").join(', '), () => names.length);
      out.writeln("  $_inline\n  String ${m[1]}(${m[2]}) => _f(${keys.length}, _n$list, [${args.join(', ')}]);");
      keys.add(m[1]!);
    } else if (line.startsWith('AppLocalizations lookupAppLocalizations(')) {
      out
        ..writeln('AppLocalizations lookupAppLocalizations(Locale locale) => AppLocalizations(locale.languageCode);')
        ..writeln();
      break;
    } else {
      out.writeln(line);
    }
  }
  for (final MapEntry(key: list, value: i) in names.entries) {
    out.writeln('const _n$i = [$list];');
  }

  final expected = arbs[_locales.first]!.keys.where((k) => !k.startsWith('@')).toSet();
  if (keys.length != expected.length || !expected.containsAll(keys)) {
    throw StateError('gen-l10n çıktısı beklenen biçimde değil: ${keys.length} metin okundu, ${expected.length} bekleniyordu.');
  }
  for (final MapEntry(:key, :value) in arbs[_locales.first]!.entries) {
    final params = value is Map ? value['placeholders'] : null;
    if (params is Map && params.values.any((p) => p is Map && p['format'] != null)) {
      throw StateError('"$key": ARB içinde tarih / sayı biçimi (format) desteklenmiyor; değeri Fmt ile biçimleyip String verin.');
    }
  }

  final texts = StringBuffer()
    ..writeln('// Üretildi: dart run tool/codegen.dart (kaynak lib/l10n/parts/*.arb); elle düzenlemeyin.')
    ..writeln('// ignore_for_file: type=lint')
    ..writeln()
    ..writeln('/// Dil → bütün metinler, AppLocalizations içindeki sırayla (okunması: message_format.dart, unpackTexts).')
    ..writeln('const localizedTexts = <String, String>{');
  for (final MapEntry(key: loc, value: texts_) in arbs.entries) {
    final joined = [for (final k in keys) (texts_[k] ?? arbs[_locales.first]![k])! as String].join('\u0000');
    texts.writeln("  '$loc': '${utf8.encode(joined).map(_literalByte).join()}',");
  }
  texts.writeln('};');

  // Eski üretimin dil başına dosyaları (app_localizations_tr.dart …) kalırsa derlenmez; klasör baştan yazılır.
  final dir = Directory('lib/l10n/generated')..createSync(recursive: true);
  const current = {'app_localizations.dart', 'app_localizations_texts.dart', 'date_data.dart'};
  for (final f in dir.listSync().whereType<File>()) {
    if (!current.contains(f.uri.pathSegments.last)) f.deleteSync();
  }
  File('${dir.path}/app_localizations_texts.dart').writeAsStringSync(texts.toString());
  File('${dir.path}/app_localizations.dart').writeAsStringSync(out.toString());
}

void _checkMissing() {
  Map<String, Object?> read(String loc) =>
      jsonDecode(File('lib/l10n/arb/app_$loc.arb').readAsStringSync()) as Map<String, Object?>;
  final tr = read('tr').keys.where((k) => !k.startsWith('@')).toSet();
  for (final loc in _locales.skip(1)) {
    final missing = tr.difference(read(loc).keys.toSet());
    if (missing.isNotEmpty) stdout.writeln('UYARI: $loc çevirisi eksik (${missing.length}): ${missing.take(20).join(', ')}');
  }
}

String get _flutter {
  // dart-sdk/bin/dart(.exe) → flutter/bin/flutter(.bat)
  final dartBin = File(Platform.resolvedExecutable).parent;
  final flutterBin = dartBin.parent.parent.parent;
  final name = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final candidate = File('${flutterBin.path}${Platform.pathSeparator}$name');
  return candidate.existsSync() ? candidate.path : 'flutter';
}

Future<void> _run(String exe, List<String> args) async {
  final p = await Process.start(exe, args, runInShell: Platform.isWindows, mode: ProcessStartMode.inheritStdio);
  final code = await p.exitCode;
  if (code != 0) {
    stderr.writeln('${args.join(' ')} başarısız ($code)');
    exitCode = code;
  }
}

Future<void> _acquire() async {
  _lock.parent.createSync(recursive: true);
  final deadline = DateTime.now().add(const Duration(minutes: 10));
  while (true) {
    try {
      _lock.createSync(exclusive: true);
      _lock.writeAsStringSync('$pid');
      return;
    } on FileSystemException {
      final age = _lock.existsSync() ? DateTime.now().difference(_lock.lastModifiedSync()) : Duration.zero;
      if (age > const Duration(minutes: 6)) {
        _lock.deleteSync();
        continue;
      }
      if (DateTime.now().isAfter(deadline)) throw StateError('codegen kilidi alınamadı');
      stdout.writeln('codegen: başka bir üretim bitene kadar bekleniyor…');
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }
}

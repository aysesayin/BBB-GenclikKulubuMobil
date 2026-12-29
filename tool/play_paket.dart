// Google Play paketini (AAB) sürümü kendisi artırarak hazırlar.
//
//   dart run tool/play_paket.dart            1.1.0+7 → 1.1.1+8 (son hane ve sürüm kodu bir artar)
//   dart run tool/play_paket.dart --kucuk    1.1.3+8 → 1.2.0+9
//   dart run tool/play_paket.dart --buyuk    1.2.0+9 → 2.0.0+10
//   dart run tool/play_paket.dart --ayni     1.1.0+7 → 1.1.0+8 (yalnız sürüm kodu artar)
//   dart run tool/play_paket.dart --surum=1.5.0
//   ... --dene                               hiçbir şeyi değiştirmeden ne yapacağını yazar
//
// Sürüm kodu: pubspec'teki `+n` ile build/play/ altındaki en büyük numaradan büyük olanın bir fazlası (Play aynı kodu
// ikinci kez kabul etmez). Paket başarıyla çıkınca pubspec.yaml'daki `version` yeni değere yazılır, dosyalar
// build/play/<sürüm>+<kod>/ altına konur (app-release.aab + çökme yığınlarını çözen symbols). Derleme düşerse pubspec
// değişmez. Yayın tarihi (Profil'in altı) derleme günü olur.
import 'dart:io';

final _versionLine = RegExp(r'^version:\s*(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?\s*$', multiLine: true);

Future<void> main(List<String> args) async {
  const known = {'--kucuk', '--buyuk', '--ayni', '--dene'};
  final unknown = args.where((a) => !known.contains(a) && !a.startsWith('--surum='));
  if (unknown.isNotEmpty) _fail('Bilinmeyen seçenek: ${unknown.join(' ')} (--kucuk, --buyuk, --ayni, --surum=X.Y.Z, --dene)');
  final dryRun = args.contains('--dene');

  final pubspec = File('pubspec.yaml');
  if (!pubspec.existsSync()) _fail('pubspec.yaml yok: komutu proje kökünde çalıştırın.');
  final text = pubspec.readAsStringSync();
  final m = _versionLine.firstMatch(text);
  if (m == null) _fail('pubspec.yaml içinde "version: X.Y.Z+N" satırı bulunamadı.');
  final current = [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  final currentCode = int.parse(m.group(4) ?? '0');

  final name = nextName(current, args);
  final code = nextCode(currentCode, packagedCodes(Directory('build/play')));
  final version = '$name+$code';
  final today = DateTime.now().toIso8601String().substring(0, 10);
  final out = Directory('build/play/$version');
  final symbols = 'build/symbols/play-$version';

  stdout.writeln('Sürüm: ${current.join('.')}+$currentCode → $version (yayın tarihi $today)');
  if (!File('push.prod.json').existsSync()) _fail('push.prod.json yok (git dışı dosya): bildirimler kapalı paket çıkmasın.');
  if (!File('android/key.properties').existsSync()) _fail('android/key.properties yok: paket Play anahtarıyla imzalanamaz.');

  final build = [
    'build', 'appbundle', '--release',
    '--target-platform', 'android-arm,android-arm64',
    '--obfuscate', '--split-debug-info=$symbols',
    '--build-name=$name', '--build-number=$code',
    '--dart-define=ENV=prod', '--dart-define=BACKEND=live',
    '--dart-define-from-file=push.prod.json',
    '--dart-define=BUILD_DATE=$today',
  ];
  if (dryRun) {
    stdout.writeln('Deneme: hiçbir şey değişmedi. Çalışacak komut:\n  flutter ${build.join(' ')}\nÇıktı: ${out.path}');
    return;
  }

  final flutter = await Process.start('flutter', build, mode: ProcessStartMode.inheritStdio, runInShell: true);
  final exit = await flutter.exitCode;
  if (exit != 0) _fail('Derleme düştü (çıkış $exit); pubspec.yaml değişmedi.', exit);

  final aab = File('build/app/outputs/bundle/release/app-release.aab');
  if (!aab.existsSync()) _fail('Derleme bitti ama ${aab.path} yok.');
  out.createSync(recursive: true);
  aab.copySync('${out.path}/app-release.aab');
  final symbolsOut = Directory('${out.path}/symbols')..createSync();
  for (final f in Directory(symbols).listSync().whereType<File>()) {
    f.copySync('${symbolsOut.path}/${f.uri.pathSegments.last}');
  }
  pubspec.writeAsStringSync(text.replaceFirst(_versionLine, 'version: $version'));

  final mb = (aab.lengthSync() / (1024 * 1024)).toStringAsFixed(1);
  stdout.writeln('\nHazır: ${out.path}/app-release.aab ($mb MB)');
  stdout.writeln('pubspec.yaml → version: $version (commit etmeyi unutmayın).');
  stdout.writeln('Play Console › Yeni sürüm oluştur › bu dosyayı yükleyin.');
}

/// Yeni sürüm adı: varsayılan son hane +1; `--kucuk` orta hane, `--buyuk` ilk hane, `--ayni` değişmez, `--surum=` elle.
String nextName(List<int> current, List<String> args) {
  final manual = args.where((a) => a.startsWith('--surum=')).map((a) => a.substring(8)).firstOrNull;
  if (manual != null) {
    if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(manual)) _fail('--surum=X.Y.Z biçiminde olmalı (ör. --surum=1.2.0).');
    return manual;
  }
  final [major, minor, patch] = current;
  if (args.contains('--buyuk')) return '${major + 1}.0.0';
  if (args.contains('--kucuk')) return '$major.${minor + 1}.0';
  if (args.contains('--ayni')) return '$major.$minor.$patch';
  return '$major.$minor.${patch + 1}';
}

/// Yeni sürüm kodu: pubspec'teki ve daha önce paketlenenlerin en büyüğünden bir fazla.
int nextCode(int pubspecCode, Iterable<int> packaged) =>
    [pubspecCode, ...packaged].reduce((a, b) => a > b ? a : b) + 1;

/// build/play/ altındaki `<sürüm>+<kod>` klasörlerinin kodları.
List<int> packagedCodes(Directory dir) => !dir.existsSync()
    ? const []
    : [
        for (final d in dir.listSync().whereType<Directory>())
          ?int.tryParse(d.uri.pathSegments.lastWhere((s) => s.isNotEmpty).split('+').last),
      ];

Never _fail(String message, [int code = 1]) {
  stderr.writeln('HATA: $message');
  exit(code);
}

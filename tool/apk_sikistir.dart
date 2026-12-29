// Sürüm APK'sını kayıpsız olarak daha sıkı sıkıştırır (Zopfli, ~%3,5) ve yeniden imzalar. Play paketine (AAB) gerekmez:
// Play indirmeyi kendisi sıkıştırır.
//
//   dart run tool/apk_sikistir.dart                 → build/app/outputs/flutter-apk/app-*-release.apk
//   dart run tool/apk_sikistir.dart <apk> …         → verilen dosyalar
//
// İmza android/key.properties'ten (build.gradle.kts ile aynı anahtar); demo paketinde ya da dosya yoksa debug anahtarı.
// Parola komut satırına yazılmaz, ortam değişkeniyle verilir. Yeni dosya doğrulanmadan eskisinin yerine geçmez.
import 'dart:io';

Future<void> main(List<String> args) async {
  try {
    await _compress(args);
  } on _Failure catch (e) {
    stderr.writeln('HATA: ${e.message}');
    exitCode = 1;
  }
}

Future<void> _compress(List<String> args) async {
  final files = args.isNotEmpty ? [for (final a in args) File(a)] : _releaseApks();
  if (files.isEmpty) _fail('Sürüm APK\'sı yok; önce README\'deki `flutter build apk` komutu.');
  final sdk = _buildTools(), exe = Platform.isWindows ? '.exe' : '';
  await Future.wait([for (final apk in files) _compressOne(apk, sdk, exe)]);
}

Future<void> _compressOne(File apk, String sdk, String exe) async {
  // Demo paketi mağaza anahtarını hiç kullanmaz (build.gradle.kts ile aynı kural).
  final demo = (await _run('$sdk/aapt2$exe', ['dump', 'packagename', apk.path])).trim().endsWith('.demo');
  final key = _Key.read(demo: demo);
  final small = File('${apk.path}.kucuk');
  try {
    await _run('$sdk/zipalign$exe', ['-f', '-z', '4', apk.path, small.path]);
    await _signer(sdk, ['sign', '--v1-signing-enabled', 'false', '--ks', key.store, '--ks-key-alias', key.alias, '--ks-pass', 'env:APK_KS', '--key-pass', 'env:APK_KEY', small.path], {
      'APK_KS': key.storePassword,
      'APK_KEY': key.keyPassword,
    });
    await _signer(sdk, ['verify', small.path]);
    await _run('$sdk/zipalign$exe', ['-c', '4', small.path]);
    final before = apk.lengthSync(), after = small.lengthSync();
    small.renameSync(apk.path);
    stdout.writeln('${apk.uri.pathSegments.last}: ${_mb(before)} → ${_mb(after)} MB');
  } finally {
    for (final f in [small, File('${small.path}.idsig')]) {
      if (f.existsSync()) f.deleteSync();
    }
  }
}

String _mb(int bytes) => (bytes / 1e6).toStringAsFixed(2);

class _Failure implements Exception {
  const _Failure(this.message);
  final String message;
}

Never _fail(String message) => throw _Failure(message);

List<File> _releaseApks() {
  final dir = Directory('build/app/outputs/flutter-apk');
  if (!dir.existsSync()) return const [];
  return [
    for (final f in dir.listSync().whereType<File>())
      if (RegExp(r'app-.*-release\.apk$').hasMatch(f.path)) f,
  ];
}

class _Key {
  const _Key(this.store, this.storePassword, this.alias, this.keyPassword);

  final String store, storePassword, alias, keyPassword;

  static _Key read({required bool demo}) {
    final p = demo ? const <String, String>{} : _properties('android/key.properties');
    if (p['storeFile'] case final file? when file.isNotEmpty) {
      // Gradle yolu android/app'e göre çözer.
      final store = File(file).isAbsolute ? file : 'android/app/$file';
      return _Key(store, p['storePassword'] ?? '', p['keyAlias'] ?? '', p['keyPassword'] ?? '');
    }
    if (!demo) stdout.writeln('UYARI: android/key.properties yok, debug anahtarıyla imzalanıyor (mağazaya yüklenemez).');
    final home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    return _Key('$home/.android/debug.keystore', 'android', 'androiddebugkey', 'android');
  }
}

/// Java `.properties`: `ad=değer`; `\\` ve `\:` kaçışları açılır.
Map<String, String> _properties(String path) {
  final f = File(path);
  if (!f.existsSync()) return const {};
  return {
    for (final line in f.readAsLinesSync())
      if (!line.trimLeft().startsWith('#') && line.contains('='))
        line.substring(0, line.indexOf('=')).trim(): line.substring(line.indexOf('=') + 1).trim().replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1]!),
  };
}

/// Android SDK'daki en yeni build-tools klasörü.
String _buildTools() {
  final sdk = _properties('android/local.properties')['sdk.dir'] ?? Platform.environment['ANDROID_HOME'];
  final dir = Directory('$sdk/build-tools');
  if (sdk == null || !dir.existsSync()) _fail('Android SDK bulunamadı (android/local.properties › sdk.dir ya da ANDROID_HOME).');
  List<int> version(Directory d) => [for (final n in d.uri.pathSegments.lastWhere((s) => s.isNotEmpty).split(RegExp(r'[.-]'))) int.tryParse(n) ?? 0];
  final all = dir.listSync().whereType<Directory>().toList()
    ..sort((a, b) {
      final x = version(a), y = version(b);
      for (var i = 0; i < 3; i++) {
        final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
        if (c != 0) return c;
      }
      return 0;
    });
  if (all.isEmpty) _fail('Android SDK build-tools kurulu değil.');
  return all.last.path;
}

Future<String> _signer(String sdk, List<String> args, [Map<String, String>? env]) {
  final home = Platform.environment['JAVA_HOME'];
  const studio = r'C:\Program Files\Android\Android Studio\jbr';
  final java = home != null && home.isNotEmpty
      ? '$home/bin/java'
      : Platform.isWindows && Directory(studio).existsSync()
      ? '$studio\\bin\\java'
      : 'java';
  return _run(java, ['-jar', '$sdk/lib/apksigner.jar', ...args], env);
}

Future<String> _run(String exe, List<String> args, [Map<String, String>? env]) async {
  final r = await Process.run(exe, args, environment: env);
  if (r.exitCode != 0) _fail('${exe.split(RegExp(r'[\\/]')).last} ${args.first}: ${r.stdout}${r.stderr}');
  return '${r.stdout}';
}

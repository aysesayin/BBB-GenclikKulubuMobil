import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Demo (mock) APK mağaza uygulamasıyla aynı paket adını ve imzayı taşımasın. Android SDK'sız ortamda Gradle
/// derlenemediğinden yapılandırma metinden denetlenir; asıl doğrulama CI'daki derlemedir.
void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final ci = File('.github/workflows/ci.yml').readAsStringSync();

  test('Gradle: demo işareti (-Pdemo ya da BACKEND=mock) sürüm derlemesine .demo eki ve ayrı ad verir', () {
    expect(gradle, contains('project.findProperty("demo")'));
    expect(gradle, contains('"BACKEND=mock"'));
    final release = gradle.substring(gradle.indexOf('release {'));
    expect(release, contains('if (isDemo)'));
    expect(release, contains('applicationIdSuffix = ".demo"'));
    expect(release, contains('resValue("string", "app_name", "Gençlik Kulübü DEMO")'));
  });

  test('Gradle: demo paketi mağaza anahtarıyla imzalanmaz', () {
    final release = gradle.substring(gradle.indexOf('release {'));
    final demoSigning = RegExp(r'signingConfig = if \(isDemo\) \{\s*(//[^\n]*\n\s*)?signingConfigs\.getByName\("debug"\)');
    expect(demoSigning.hasMatch(release), isTrue);
  });

  test('CI: yalnız dev (mock) APK demo işaretiyle derlenir', () {
    expect(ci, contains("\${{ matrix.env == 'dev' && '--android-project-arg=demo=true' || '' }}"));
    expect(ci, contains("--dart-define=BACKEND=\${{ matrix.env == 'dev' && 'mock' || 'live' }}"));
  });
}

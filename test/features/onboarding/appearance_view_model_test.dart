import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/appearance_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test('kayıtlı tercihle açılır; Kolay seçilip Devam → yazılır, hikâye atlanıp karşılamaya gidilir', () async {
    final prefs = await testPrefs();
    final vm = AppearanceViewModel(prefs);
    expect(vm.easy, isFalse);

    var notified = 0;
    vm.addListener(() => notified++);
    vm.select(easy: true);
    vm.select(easy: true);
    expect(vm.easy, isTrue);
    expect(notified, 1);
    expect(prefs.easyMode, isFalse);

    expect(await vm.confirm(), Routes.welcome);
    expect(prefs.easyMode, isTrue);
  });

  test('Kolay Mod açıkken gelinirse Kolay seçili; Normal seçilip Devam → kapanır, hikâyeye gidilir', () async {
    final prefs = await testPrefs(easy: true);
    final vm = AppearanceViewModel(prefs);
    expect(vm.easy, isTrue);
    vm.select(easy: false);
    expect(await vm.confirm(), Routes.onboarding);
    expect(prefs.easyMode, isFalse);
  });

  test('Ayarlar: Kaydet yalnız tercihi yazar', () async {
    final prefs = await testPrefs();
    final vm = AppearanceViewModel(prefs)..select(easy: true);
    await vm.save();
    expect(prefs.easyMode, isTrue);
  });
}

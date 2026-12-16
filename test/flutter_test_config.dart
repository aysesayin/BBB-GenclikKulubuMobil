import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Her test dosyasında çalışır: ekranların bellekteki son verisi (anında açılış) bir testten ötekine taşınmasın.
/// API önbelleği SharedPreferences'ta (sahte değerler); dosya deposu `api_file_cache_test.dart`'ta ayrıca sınanır.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  CacheStore.apiDirectory = () async => null;
  setUp(LoadableViewModel.clearMemo);
  await testMain();
}

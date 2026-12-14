import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// Her test dosyasında çalışır: ekranların bellekteki son verisi (anında açılış) bir testten ötekine taşınmasın.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(LoadableViewModel.clearMemo);
  await testMain();
}

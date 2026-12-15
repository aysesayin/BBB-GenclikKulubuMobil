import 'package:bbb_genclik_kulubu_app/core/base/more_backoff.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('başarısız sayfadan sonra süre dolana dek kapalı; başarı ve sıfırlama açar', () {
    var now = DateTime(2026, 12, 15, 10);
    final more = MoreBackoff(now: () => now);
    expect(more.blocked, isFalse);

    more.record(const Failure(NetworkException()));
    expect(more.blocked, isTrue);
    now = now.add(MoreBackoff.defaultWait - const Duration(milliseconds: 1));
    expect(more.blocked, isTrue);
    now = now.add(const Duration(milliseconds: 1));
    expect(more.blocked, isFalse, reason: 'süre dolunca kaydırma yeniden isteyebilir');

    more.record(const Failure(NetworkException()));
    more.reset();
    expect(more.blocked, isFalse, reason: 'yenileme beklemeyi kaldırır');

    more.record(const Failure(NetworkException()));
    more.record(const Success(1));
    expect(more.blocked, isFalse);
  });
}

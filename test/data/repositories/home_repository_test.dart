import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/home_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/home_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Service extends Mock implements HomeService {}

void main() {
  late _Service service;
  late DateTime now;
  late HomeRepositoryImpl repo;
  var calls = 0;

  setUp(() {
    service = _Service();
    now = DateTime(2026, 12, 14, 9);
    calls = 0;
    when(service.home).thenAnswer((_) async => Success(HomeFeed(unreadCount: ++calls)));
    repo = HomeRepositoryImpl(service, now: () => now);
  });

  test('önceden istenen akış Keşfet açılınca yeniden istenmez; sonraki yükleme yeni istek atar', () async {
    repo.prefetch();
    now = now.add(const Duration(seconds: 3)); // açılış animasyonu
    expect((await repo.fetchHome()).dataOrNull?.unreadCount, 1);
    expect((await repo.fetchHome()).dataOrNull?.unreadCount, 2);
    verify(service.home).called(2);
  });

  test('önceden çekilen akış eskidiyse kullanılmaz', () async {
    repo.prefetch();
    now = now.add(HomeRepositoryImpl.prefetchMaxAge);
    expect((await repo.fetchHome()).dataOrNull?.unreadCount, 2);
  });

  test('önceden çekme yoksa her yükleme yeni istek', () async {
    await repo.fetchHome();
    await repo.fetchHome();
    verify(service.home).called(2);
  });
}

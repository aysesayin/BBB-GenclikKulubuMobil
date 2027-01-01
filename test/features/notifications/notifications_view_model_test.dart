import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/notifications/app_notification.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/notification_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/notifications/view_model/notifications_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockNotificationRepository extends Mock implements NotificationRepository {}

final _now = DateTime(2026, 10, 16, 10);

final _items = [
  AppNotification(
    id: 'n1',
    category: NotificationCategory.earn,
    title: '+750 BUAN',
    createdAt: DateTime(2026, 10, 16, 9, 12),
    unread: true,
  ),
  AppNotification(
    id: 'n2',
    category: NotificationCategory.opportunity,
    title: 'Extrempark',
    createdAt: DateTime(2026, 10, 16, 8, 30),
    unread: true,
  ),
  AppNotification(id: 'n3', category: NotificationCategory.reservation, title: 'Havuz', createdAt: DateTime(2026, 10, 15, 18, 45)),
  AppNotification(id: 'n4', category: NotificationCategory.announcement, title: 'Kış dönemi', createdAt: DateTime(2026, 10, 12, 11)),
  AppNotification(id: 'n5', category: NotificationCategory.earn, title: 'Eski', createdAt: DateTime(2026, 9, 1)),
];

void main() {
  late _MockNotificationRepository repo;

  setUpAll(() => registerFallbackValue(NotificationCategory.earn));

  setUp(() {
    repo = _MockNotificationRepository();
    when(() => repo.list(category: any(named: 'category'))).thenAnswer((_) async => Success(_items));
    when(() => repo.readAll()).thenAnswer((_) async => const Success<void>(null));
    when(() => repo.read(any())).thenAnswer((_) async => const Success<void>(null));
  });

  NotificationsViewModel build() => NotificationsViewModel(repo, clock: () => _now);

  test('yükleme ve gün grupları', () async {
    final vm = build();
    await vm.load();
    expect(vm.state, isA<ViewSuccess<List<AppNotification>>>());
    expect(vm.sections.map((s) => s.group), [
      NotificationGroup.today,
      NotificationGroup.yesterday,
      NotificationGroup.thisWeek,
      NotificationGroup.earlier,
    ]);
    expect(vm.sections.first.items.map((n) => n.id), ['n1', 'n2']);
    expect(vm.hasUnread, isTrue);
  });

  test('kategori seçimi yeniden yüklemez, eldeki listeyi hemen süzer (boş uyarısı yanıp sönmez)', () async {
    final vm = build();
    await vm.load();
    vm.selectCategory(NotificationCategory.earn);
    expect(vm.category, NotificationCategory.earn);
    expect(vm.visible.map((n) => n.id), ['n1', 'n5']);

    // Kategoriden kategoriye geçişte liste bir an bile boş kalmaz.
    vm.selectCategory(NotificationCategory.opportunity);
    expect(vm.state, isA<ViewSuccess<List<AppNotification>>>());
    expect(vm.visible.map((n) => n.id), ['n2']);
    expect(vm.sections, isNotEmpty);

    vm.selectCategory(NotificationCategory.event);
    expect(vm.sections, isEmpty, reason: 'gerçekten boş kategori');

    vm.selectCategory(null);
    expect(vm.visible.length, 5);
    verify(() => repo.list()).called(1);
  });

  test('aşağı çekip yenilerken liste kalır ("Hepsi bu kadar" gelip gitmez)', () async {
    final vm = build();
    await vm.load();
    final pending = Completer<ApiResult<List<AppNotification>>>();
    when(() => repo.list(category: any(named: 'category'))).thenAnswer((_) => pending.future);

    final refreshing = vm.refresh();
    expect(vm.state, isA<ViewLoading<List<AppNotification>>>());
    expect(vm.sections, isNotEmpty);
    expect(vm.visible.length, 5);
    expect(vm.hasUnread, isTrue, reason: '"Tümünü okundu yap" yenilemede sönmez');

    // Yenileme sürerken açılan satır da okundu işaretlenir.
    await vm.markRead('n1');
    expect(vm.state, isA<ViewLoading<List<AppNotification>>>());
    expect(vm.visible.firstWhere((n) => n.id == 'n1').unread, isFalse);

    pending.complete(Success(_items));
    await refreshing;
    expect(vm.state, isA<ViewSuccess<List<AppNotification>>>());
    expect(vm.visible.length, 5);
  });

  test('tümünü okundu yap yenileme sürerken de çalışır; hatada yenilemenin getirdiği liste geri alınmaz', () async {
    final vm = build();
    await vm.load();
    final list = Completer<ApiResult<List<AppNotification>>>();
    final readAll = Completer<ApiResult<void>>();
    when(() => repo.list(category: any(named: 'category'))).thenAnswer((_) => list.future);
    when(() => repo.readAll()).thenAnswer((_) => readAll.future);

    final refreshing = vm.refresh();
    final reading = vm.readAll();
    expect(vm.hasUnread, isFalse, reason: 'iyimser');

    list.complete(Success(_items));
    await refreshing;
    readAll.complete(const Failure<void>(NetworkException()));
    expect(await reading, isFalse);
    expect(vm.state, isA<ViewSuccess<List<AppNotification>>>(), reason: 'eski "yükleniyor" durumu geri gelmez');
    expect(vm.hasUnread, isTrue);
  });

  test('tümünü okundu yap — iyimser, başarı', () async {
    final vm = build();
    await vm.load();
    expect(await vm.readAll(), isTrue);
    expect(vm.hasUnread, isFalse);
    verify(() => repo.readAll()).called(1);
    expect(await vm.readAll(), isFalse, reason: 'okunmamış kalmadı');
  });

  test('tümünü okundu yap — hata olursa geri alınır', () async {
    when(() => repo.readAll()).thenAnswer((_) async => const Failure<void>(NetworkException()));
    final vm = build();
    await vm.load();
    expect(await vm.readAll(), isFalse);
    expect(vm.hasUnread, isTrue);
  });

  test('satır açılınca okundu işaretlenir ve kaydedilir; okunmuş satır yeniden kaydedilmez', () async {
    final vm = build();
    await vm.load();
    await vm.markRead('n1');
    expect(vm.state.dataOrNull!.firstWhere((n) => n.id == 'n1').unread, isFalse);
    expect(vm.state.dataOrNull!.firstWhere((n) => n.id == 'n2').unread, isTrue);
    verify(() => repo.read('n1')).called(1);

    await vm.markRead('n1'); // zaten okundu
    await vm.markRead('n3'); // hiç okunmamış değil
    verifyNever(() => repo.read(any()));
  });

  test('groupOf sınırları', () {
    expect(NotificationsViewModel.groupOf(DateTime(2026, 10, 16, 0, 1), _now), NotificationGroup.today);
    expect(NotificationsViewModel.groupOf(DateTime(2026, 10, 15, 23, 59), _now), NotificationGroup.yesterday);
    expect(NotificationsViewModel.groupOf(DateTime(2026, 10, 10), _now), NotificationGroup.thisWeek);
    expect(NotificationsViewModel.groupOf(DateTime(2026, 10, 9), _now), NotificationGroup.earlier);
  });

  test('sunucunun UTC saati yerel saate çevrilir: satır saati ve Bugün / Dün ayrımı kaymaz', () {
    AppNotification sentAt(DateTime local) => NotificationMappers.notification({
      'bildirimId': 'g1',
      'olayKodu': 'GENEL_DUYURU',
      'kanal': 'UYGULAMA_ICI',
      'icerik': 'Duyuru',
      'gonderilmeTarihi': local.toUtc().toIso8601String(),
    });
    final morning = DateTime(2026, 10, 16, 9, 58);
    expect(sentAt(morning).createdAt, morning); // 06:58 (UTC) değil
    expect(sentAt(morning).createdAt.isUtc, isFalse);
    // Gece yarısından hemen sonra gelen, UTC'de bir önceki güne düşse de bugünündür.
    expect(NotificationsViewModel.groupOf(sentAt(DateTime(2026, 10, 16, 0, 30)).createdAt, _now), NotificationGroup.today);
  });

  test('groupOf çevrilmemiş UTC anı da yerel güne koyar (00.00-03.00 arası)', () {
    for (final local in [DateTime(2026, 10, 16), DateTime(2026, 10, 16, 1, 30), DateTime(2026, 10, 16, 2, 59)]) {
      expect(NotificationsViewModel.groupOf(local.toUtc(), _now), NotificationGroup.today, reason: '$local');
    }
    expect(NotificationsViewModel.groupOf(DateTime(2026, 10, 15, 23, 59).toUtc(), _now), NotificationGroup.yesterday);
  });

  test('mock notifications.json modele çözülür', () {
    final json = jsonDecode(File('assets/mock/notifications.json').readAsStringSync()) as Map<String, dynamic>;
    final items = ((json['data'] as Map)['items'] as List).map((e) => AppNotification.fromJson(e as Map<String, dynamic>)).toList();
    expect(items.where((n) => n.unread).length, 3);
    expect(items.first.link?.type, 'history');
  });
}

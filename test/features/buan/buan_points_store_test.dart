import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/points/buan_points_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  /// Canlı düzen: cüzdan ucu yok, pazar kapalı, puan `puanlarim`'dan.
  void live({required int earned, int pending = 0, bool market = false}) {
    when(() => repo.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => market);
    when(() => repo.points(page: any(named: 'page')))
        .thenAnswer((_) async => Success(PointsPage(earned: earned, pending: pending)));
  }

  setUp(() => repo = MockBuanRepository());

  test('canlıda kazanılan toplam ve yolda puan okunur', () async {
    live(earned: 1250, pending: 300);
    final store = BuanPointsStore(repo);
    final r = await store.refresh();
    expect(store.balance, 1250);
    expect(store.pending, 300);
    expect(r.earned, 1250);
    expect(r.marketOpen, isFalse);
  });

  test('pazar açıkken harcanabilir bakiye gösterilir (her sayfada aynı sayı)', () async {
    live(earned: 1250, market: true);
    repo.balanceNotifier.value = 900;
    final store = BuanPointsStore(repo);
    await store.refresh();
    expect(store.balance, 900);
  });

  group('BU\'AN özeti (buan/ozetim, tek kaynak)', () {
    test('cüzdan açık: harcanabilir paylaşılan bakiyeye, onay bekleyen yolda puana; hediye-bakiyem istenmez', () async {
      live(earned: 1250, pending: 300, market: true);
      when(() => repo.summary()).thenAnswer((_) async {
        repo.balanceNotifier.value = 900; // gerçek repository harcanabilir puanı paylaşılan bakiyeye yazar
        return const Success(BuanSummary(spendable: 900, reserved: 100, totalEarned: 2000, spent: 500, pendingApproval: 70));
      });
      final store = BuanPointsStore(repo);
      final r = await store.refresh();
      expect((store.balance, store.pending, r.earned, r.marketOpen), (900, 70, 2000, true));
      expect(store.summary?.reserved, 100);
      expect(store.summaryFailed, isFalse);
      verifyNever(() => repo.loadGiftBalance());
    });

    test('cüzdan kapalı: sayı toplam kazanılan (özetten), kutu notu çizer', () async {
      live(earned: 1250);
      when(() => repo.summary())
          .thenAnswer((_) async => const Success(BuanSummary(totalEarned: 2000, pendingApproval: 0, wallet: BuanWalletState.closed)));
      final store = BuanPointsStore(repo);
      await store.refresh();
      expect(store.balance, 2000);
      expect(store.summary?.wallet, BuanWalletState.closed);
    });

    test('uç yoksa (eski sunucu) eski türetme: puanlarim + hediye-bakiyem; kutu yok', () async {
      live(earned: 1250, pending: 300, market: true);
      final store = BuanPointsStore(repo);
      await store.refresh();
      expect((store.balance, store.pending, store.summary, store.summaryFailed), (1250, 300, null, false));
      verify(() => repo.loadGiftBalance()).called(1);
    });

    test('ağ hatası: hiç okunmadıysa "alınamadı"; okunmuş özet hatada kalır', () async {
      live(earned: 1250);
      when(() => repo.summary()).thenAnswer((_) async => const Failure(NetworkException()));
      final store = BuanPointsStore(repo);
      await store.refresh();
      expect((store.summary, store.summaryFailed), (null, true));
      when(() => repo.summary()).thenAnswer((_) async => const Success(BuanSummary(totalEarned: 5, wallet: BuanWalletState.notLinked)));
      await store.refresh();
      expect((store.summary?.wallet, store.summaryFailed), (BuanWalletState.notLinked, false));
      when(() => repo.summary()).thenAnswer((_) async => const Failure(NetworkException()));
      await store.refresh();
      expect((store.summary?.wallet, store.summaryFailed), (BuanWalletState.notLinked, false));
    });
  });

  test('mock cüzdanın bakiyesi ve bekleyeni okunur', () async {
    when(() => repo.wallet()).thenAnswer((_) async => const Success(BuanWallet(balance: 12450, pending: 2000)));
    final store = BuanPointsStore(repo);
    await store.refresh();
    expect(store.balance, 12450);
    expect(store.pending, 2000);
  });

  test('yüklenmemiş puanların ayrıntısı: yükleniyor + onay bekliyor; yazılan ve çocuğunki listede yok', () async {
    live(earned: 1000);
    when(() => repo.points(page: any(named: 'page'))).thenAnswer(
      (_) async => Success(
        PointsPage(
          earned: 1000,
          pending: 900,
          items: [
            BuanTransaction(id: '1', title: 'Adım At', amount: 750, createdAt: DateTime(2026, 12, 18), status: BuanTxStatus.queued),
            BuanTransaction(id: '2', title: 'Fikrin ile Kazan', amount: 150, createdAt: DateTime(2026, 12, 17), status: BuanTxStatus.pending),
            BuanTransaction(id: '3', title: 'Günlük Şans', amount: 50, createdAt: DateTime(2026, 12, 16)),
            BuanTransaction(id: '4', title: 'Satranç', amount: 300, createdAt: DateTime(2026, 12, 15), status: BuanTxStatus.queued, forChild: true),
          ],
        ),
      ),
    );
    final store = BuanPointsStore(repo);
    await store.refresh();
    expect(store.pendingItems, const [
      BuanPendingItem(title: 'Adım At', amount: 750),
      BuanPendingItem(title: 'Fikrin ile Kazan', amount: 150, needsApproval: true),
    ]);

    // Az önce gönderilen anket listenin başında, adıyla.
    store.expect(500, title: 'Gençlik Anketi');
    expect(store.pendingItems.first, const BuanPendingItem(title: 'Gençlik Anketi', amount: 500));
    expect(store.pendingItems, hasLength(3));
  });

  test('okuma başarısızsa eski değer kalır', () async {
    live(earned: 1250, pending: 100);
    final store = BuanPointsStore(repo);
    await store.refresh();
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(NetworkException()));
    await store.refresh();
    expect(store.balance, 1250);
    expect(store.pending, 100);
  });

  test('aynı anda açılan sayfalar tek okuma yapar', () async {
    live(earned: 10);
    final store = BuanPointsStore(repo);
    await Future.wait([store.refresh(), store.refresh(), store.refresh()]);
    verify(() => repo.points(page: any(named: 'page'))).called(1);
  });

  test('anket önizlemesi uyarıyı hemen gösterir, sunucu işleyince iki kez sayılmaz', () async {
    live(earned: 1000);
    final store = BuanPointsStore(repo);
    await store.refresh();
    expect(store.pending, 0);

    store.expect(500, title: 'Anket');
    expect(store.pending, 500);

    // Sunucu olayı henüz işlemedi: önizleme durur.
    await store.refresh();
    expect(store.pending, 500);

    // Olay işlendi: puan sunucuda yolda (bekleyenToplam) → önizleme düşer, toplam aynı kalır.
    live(earned: 1000, pending: 500);
    await store.refresh();
    expect(store.pending, 500);

    // Puan hesaba yazıldı: yolda kalmadı, sayı arttı.
    live(earned: 1500);
    await store.refresh();
    expect(store.pending, 0);
    expect(store.balance, 1500);
  });

  test('kullanıcı değişince sayılar silinir; misafirde ağa çıkılmaz', () async {
    live(earned: 1250, pending: 300);
    final session = ChangeNotifier();
    String? user = 'u1';
    final store = BuanPointsStore(repo, session: session, userId: () => user);
    await store.refresh();
    store.expect(50, title: 'Anket');
    expect(store.balance, 1250);

    user = null;
    session.notifyListeners();
    expect(store.balance, isNull);
    expect(store.pending, 0);

    clearInteractions(repo);
    final r = await store.refresh();
    expect(r.wallet.errorOrNull, isA<UnavailableException>());
    verifyNever(() => repo.points(page: any(named: 'page')));
  });

  test('paylaşılan bakiye değişince (hediye alındı) dinleyenler haberdar olur', () async {
    live(earned: 1250, market: true);
    repo.balanceNotifier.value = 900;
    final store = BuanPointsStore(repo);
    await store.refresh();
    var calls = 0;
    store.addListener(() => calls++);
    repo.balanceNotifier.value = 400;
    expect(calls, 1);
    expect(store.balance, 400);
  });
}

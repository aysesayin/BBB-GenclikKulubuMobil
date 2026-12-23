import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/widgets/history_widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_summary_box.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light,
  locale: const Locale('tr'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
);

final _at = DateTime(2026, 12, 22, 9, 10);

BuanTransaction _row(
  String id, {
  BuanTxSource source = BuanTxSource.bonus,
  BuanBonusKind? kind,
  BuanTxStatus status = BuanTxStatus.done,
  String? note,
}) => BuanTransaction(id: id, title: 'Satır $id', amount: 100, createdAt: _at, source: source, bonusKind: kind, status: status, note: note);

/// BU'AN geçmişi satırı (sitedeki `BuanGorevGecmisi`) ve bakiye kutusu (sitedeki `BuanBakiyeKutusu`) metinleri.
void main() {
  group('geçmiş satırı', () {
    testWidgets('tür etiketi: Görev, bonus türleri, tanınmayan bonus "Bonus"; durum etiketleri sitedeki gibi', (tester) async {
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              for (final t in [
                _row('g', source: BuanTxSource.buan),
                _row('s', kind: BuanBonusKind.streak, status: BuanTxStatus.queued),
                _row('v', kind: BuanBonusKind.level, status: BuanTxStatus.failed),
                _row('r', kind: BuanBonusKind.badge, status: BuanTxStatus.pending),
                _row('l', kind: BuanBonusKind.league),
                _row('f', kind: BuanBonusKind.opportunity),
                _row('u'),
              ])
                TransactionRow(tx: t, history: true),
            ],
          ),
        ),
      );
      expect(find.textContaining('· Görev · Puan yüklendi'), findsOneWidget);
      expect(find.textContaining('· Seri bonusu · Yüklenecek'), findsOneWidget);
      expect(find.textContaining('· Seviye bonusu · Yüklenemedi'), findsOneWidget);
      expect(find.textContaining('· Rozet bonusu · Onay bekliyor'), findsOneWidget);
      expect(find.textContaining('· Lig bonusu · Puan yüklendi'), findsOneWidget);
      expect(find.textContaining('· Fırsat kullanımı · Puan yüklendi'), findsOneWidget);
      expect(find.textContaining('· Bonus · Puan yüklendi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ret gerekçesi yalnız reddedilen görevde "Gerekçe: …"; bonusta yazılmaz', (tester) async {
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              TransactionRow(tx: _row('g', source: BuanTxSource.buan, status: BuanTxStatus.rejected, note: 'Takip görünmüyor.'), history: true),
              TransactionRow(tx: _row('b', kind: BuanBonusKind.streak, status: BuanTxStatus.rejected, note: 'Bonus notu'), history: true),
            ],
          ),
        ),
      );
      expect(find.text('Gerekçe: Takip görünmüyor.'), findsOneWidget);
      expect(find.textContaining('· Görev · Reddedildi'), findsOneWidget);
      expect(find.textContaining('Bonus notu'), findsNothing);
    });

    testWidgets('Puanlarım satırı (history: false) eski etiketlerle kalır', (tester) async {
      await tester.pumpWidget(_app(TransactionRow(tx: _row('s', kind: BuanBonusKind.streak))));
      expect(find.textContaining('Giriş serisi bonusu'), findsOneWidget);
      expect(find.textContaining('Puan yüklendi'), findsNothing);
    });
  });

  group('bakiye kutusu', () {
    testWidgets('cüzdan açık: başlık, harcanabilir, rezerve notu ve üç kalem', (tester) async {
      await tester.pumpWidget(
        _app(
          const BuanSummaryBox(
            summary: BuanSummary(spendable: 12450, reserved: 800, totalEarned: 21250, spent: 8000, pendingApproval: 900),
            framed: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("HARCANABİLİR BU'AN"), findsOneWidget);
      expect(find.text('12.450'), findsOneWidget);
      expect(find.text("800 BU'AN hediye talebine ayrıldı"), findsOneWidget);
      expect(find.text('Toplam kazanılan'), findsOneWidget);
      expect(find.text('Bu sitede kazandığın, bonuslar dahil'), findsOneWidget);
      expect(find.text('21.250'), findsOneWidget);
      expect(find.text('Harcanan'), findsOneWidget);
      expect(find.text('Hediyelere harcadığın'), findsOneWidget);
      expect(find.text('8.000'), findsOneWidget);
      expect(find.text('Onay bekleyen'), findsOneWidget);
      expect(find.text('Onaylanınca bakiyene eklenecek'), findsOneWidget);
      expect(find.text('900'), findsOneWidget);
      expect(find.text('Yeniden dene'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final (state, text, retry) in [
      (BuanWalletState.closed, 'Bakiyen ve hediye pazarı yakında burada.', false),
      (BuanWalletState.notLinked, 'Bakiyeni görmek için hesabını Bursa Hesabı ile bağla.', false),
      (BuanWalletState.unavailable, 'Bakiyen şu an alınamadı.', true),
    ]) {
      testWidgets('cüzdan $state: sayı yerine not, döküm yine görünür, okunamayan kalem "—"', (tester) async {
        var retried = 0;
        await tester.pumpWidget(
          _app(
            BuanSummaryBox(
              summary: BuanSummary(totalEarned: 2500, pendingApproval: 50, wallet: state),
              onRetry: () => retried++,
              framed: true,
            ),
          ),
        );
        expect(find.text(text), findsOneWidget);
        expect(find.text('2.500'), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(find.textContaining('hediye talebine ayrıldı'), findsNothing);
        expect(find.text('Yeniden dene'), retry ? findsOneWidget : findsNothing);
        if (retry) {
          await tester.tap(find.text('Yeniden dene'));
          expect(retried, 1);
        }
      });
    }

    testWidgets('özet hiç okunamadı: yalnız hata notu ve "Yeniden dene"', (tester) async {
      var retried = 0;
      await tester.pumpWidget(_app(BuanSummaryBox(summary: null, failed: true, onRetry: () => retried++, framed: true)));
      expect(find.text('Bakiyen şu an alınamadı.'), findsOneWidget);
      expect(find.text('Toplam kazanılan'), findsNothing);
      await tester.tap(find.text('Yeniden dene'));
      expect(retried, 1);
    });
  });
}

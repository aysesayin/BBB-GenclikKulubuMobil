import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_celebration.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_management.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_profile.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/celebration/buan_celebration_card.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/widgets/history_widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_tiers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_hero.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_hero_parts.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/holo_card.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/widgets/summit_card.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/widgets/child_detail_sections.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/profile_header.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// BU'AN seviye adlarının taşma denetimi: backend'de 10'dan çok seviye ve uzun ad olabilir (site dar ekranda
/// taşıyordu). Her gösterim 320 px genişlikte, yazı ×1 ve ×2 ile çizilir; taşma olursa `takeException` yakalar.
const _long = 'Efsanevi Gençlik Kulübü Büyük Kaşifi';
final _tiers = [for (var i = 1; i <= 15; i++) i == 15 ? _long : 'Seviye $i'];
final _level = BuanLevel(level: 15, name: _long, nextName: '$_long II', pointsToNext: 1234567, progress: .93, tiers: _tiers);

Future<void> _pump(WidgetTester tester, Widget child, double scale, {bool scroll = true}) async {
  tester.view
    ..physicalSize = const Size(320 * 3, 640 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, app) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: app!),
      home: Scaffold(
        body: scroll ? SingleChildScrollView(padding: const EdgeInsets.all(20), child: child) : Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  for (final scale in [1.0, 2.0]) {
    group('320 px, yazı ×$scale', () {
      testWidgets('BU\'AN hero seviye kartı: 15. seviyenin uzun adı çipte kısalır, 15 seviye adı satıra sığar', (tester) async {
        await _pump(tester, BuanHero(balance: 12450, level: _level, onHistory: () {}), scale);
        expect(tester.takeException(), isNull);
        final chip = find.descendant(of: find.byType(HeroLevelCard), matching: find.text('Sv 15 · $_long'));
        expect(chip, findsOneWidget);
        expect(tester.widget<Text>(chip).overflow, TextOverflow.ellipsis);
        final card = tester.getSize(find.byType(HeroLevelCard));
        expect(tester.getSize(chip).width, lessThanOrEqualTo(card.width * .5));
      });

      testWidgets('seviye kartı: sonraki seviye yoksa çip satırın tamamını kullanır, yine taşmaz', (tester) async {
        await _pump(tester, HeroLevelCard(level: BuanLevel(level: 15, name: _long, progress: 1, tiers: _tiers)), scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Sv 15 · $_long'), findsOneWidget);
      });

      testWidgets('kutlama kartı: "Yeni seviye: …" uzun adla alt satıra geçer', (tester) async {
        await _pump(
          tester,
          BuanCelebrationCard(
            data: const BuanCelebration(items: [BuanCelebrationItem(type: BuanCelebrationType.level, title: _long, amount: 500)], total: 500),
            onDone: () {},
          ),
          scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Yeni seviye: $_long'), findsOneWidget);
      });

      testWidgets('BU\'AN geçmişi: seviye bonusu satırı uzun başlıkla', (tester) async {
        final tx = BuanTransaction(
          id: 'b1',
          title: '15. seviye bonusu · $_long',
          amount: 1500,
          createdAt: DateTime(2026, 12, 22, 9, 10),
          source: BuanTxSource.bonus,
          bonusKind: BuanBonusKind.level,
        );
        await _pump(tester, Column(children: [TransactionRow(tx: tx, history: true), TransactionRow(tx: tx)]), scale);
        expect(tester.takeException(), isNull);
      });

      testWidgets('profil başlığı: "Sv 15 · …" çipi', (tester) async {
        const user = UserProfile(id: 'u', firstName: 'Ayşe', lastName: 'Su', level: 15, levelName: _long);
        await _pump(tester, ProfileHeader(user: user, onEditAvatar: () {}), scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Sv 15 · $_long'), findsOneWidget);
      });

      testWidgets('çocuk özeti: BU\'AN kutusunda seviye adı', (tester) async {
        const summary = ChildSummary(id: 'c1', name: 'Ali', buan: ChildBuanSummary(totalEarned: 1240, levelName: _long, giftCount: 2));
        await _pump(tester, const ChildSummaryCard(summary: summary), scale);
        expect(tester.takeException(), isNull);
        expect(find.text(_long), findsOneWidget);
      });

      testWidgets('diğer ligler penceresi: uzun kademe adı ve "Senin ligin" satırda', (tester) async {
        // Pencere en üst ligden başlar: uzun adlı lig ikinci satırda.
        final tiers = [for (var i = 1; i <= 15; i++) BuanLeagueTier(order: i, name: i == 14 ? _long : 'Kademe $i', mine: i == 14)];
        await _pump(
          tester,
          Builder(
            builder: (context) => TextButton(onPressed: () => pickLeagueTier(context, tiers, 14), child: const Text('Ligler')),
          ),
          scale,
        );
        await tester.tap(find.text('Ligler'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.text('$_long Lig'), findsOneWidget);
      });

      testWidgets('kayıt sonu kartı (zirve): seviye rozeti kısalır', (tester) async {
        await _pump(
          tester,
          const SummitCard(flip: 0, name: 'Ayşe Su', memberNo: '0016 4821', level: 'Sv 15 · $_long', qrData: 'x', checkInCode: ''),
          scale,
        );
        expect(tester.takeException(), isNull);
        expect(tester.widget<Text>(find.text('Sv 15 · $_long')).overflow, TextOverflow.ellipsis);
      });

      testWidgets('Gençlik kartı (misafir önizlemesi dahil): uzun seviye adı ve Personel', (tester) async {
        await _pump(
          tester,
          const HoloCard(name: 'Ayşe Su', memberNo: '', userCode: 'K7M2-X9PA', levelLabel: _long, staff: true, semanticLabel: 'kart', live: false, qrBadge: true),
          scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Personel'), findsOneWidget);
      });
    });
  }
}

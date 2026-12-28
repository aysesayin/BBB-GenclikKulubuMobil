import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view/league_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_join.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_status_card.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/season_countdown.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

/// Lig ekranı (A tasarımı): tek durum kartı (lig, kalan süre, sıra, haftalık ve toplam puan, üst lige kalan) + sade
/// sıralama. Diğer ligler lig adından açılır; başka lig salt okunurdur, "Kendi ligime dön" geri getirir.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    registerFallbackValue(BuanLeagueScope.global);
  });

  const names = {1: 'Bronz', 2: 'Gümüş', 3: 'Altın', 4: 'Elmas', 5: 'Efsane'};
  BuanLeague at(int shown, {bool empty = false, BuanLeagueJoin join = BuanLeagueJoin.joined}) => league().copyWith(
    join: join,
    tiers: [for (final MapEntry(:key, :value) in names.entries) BuanLeagueTier(order: key, name: value, mine: key == 2)],
    ownTier: 2,
    shownTier: shown,
    tierName: names[shown]!,
    promoteTo: names[shown + 1],
    relegateTo: names[shown - 1],
    districtBrowsable: false,
    serverZones: true,
    me: shown == 2 && join == BuanLeagueJoin.joined ? league().me : null,
    entries: empty
        ? const []
        : [
            for (final e in league().entries)
              e.copyWith(
                isMe: e.isMe && shown == 2 && join == BuanLeagueJoin.joined,
                zone: e.rank <= 10 ? BuanLeagueZone.promotion : (e.rank > 12 ? BuanLeagueZone.relegation : null),
              ),
          ],
  );

  Future<MockBuanRepository> pump(
    WidgetTester tester, {
    bool dark = false,
    double scale = 1,
    int? balance,
    BuanLeagueJoin join = BuanLeagueJoin.joined,
    int? failing,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockBuanRepository(balance: balance);
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(UnavailableException()));
    when(repo.childLeagues).thenAnswer((_) async => const Success([]));
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
        tier: any(named: 'tier'),
      ),
    ).thenAnswer((i) async {
      final tier = i.namedArguments[#tier] as int? ?? 2;
      if (tier == failing) return const Failure(NetworkException());
      if (i.namedArguments[#scope] == BuanLeagueScope.district) {
        final all = at(2);
        return Success(
          all.copyWith(
            scope: BuanLeagueScope.district,
            entries: [
              for (final (k, e) in all.entries.where((e) => e.districtId == 'dst-nilufer').indexed) e.copyWith(rank: k + 1, zone: null),
            ],
          ),
        );
      }
      return Success(at(tier, empty: tier == 5, join: join));
    });
    when(() => repo.joinLeague(districtId: any(named: 'districtId'))).thenAnswer((_) async => Success(at(2)));
    if (sl.isRegistered<BuanRepository>()) sl.unregister<BuanRepository>();
    sl.registerSingleton<BuanRepository>(repo);
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const LeagueView())]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        routerConfig: router,
      ),
    );
    await settle(tester);
    return repo;
  }

  /// Karttaki lig adına dokunup pencereden ligi seçer.
  Future<void> pick(WidgetTester tester, String name) async {
    await tester.tap(find.descendant(of: find.byType(LeagueStatusCard), matching: find.textContaining(' Lig')).first);
    await settle(tester);
    await tester.ensureVisible(find.widgetWithText(ListTile, '$name Lig'));
    await tester.tap(find.widgetWithText(ListTile, '$name Lig'));
    await settle(tester);
  }

  Finder inCard(String text) => find.descendant(of: find.byType(LeagueStatusCard), matching: find.text(text));

  testWidgets('durum kartı: sıra, bu hafta, toplam ve üst lige kalan; altında tek sıralama', (tester) async {
    await pump(tester, balance: 12450);
    for (final t in ['Gümüş Lig', '14.', 'sıradasın', '5.600', 'bu hafta', '12.450', 'toplam puanın', 'İlk 10 için 820 puan kaldı', 'Altın Lig']) {
      expect(inCard(t), findsOneWidget, reason: t);
    }
    // Ekran okuyucu: değer ve etiketi birlikte okunur; lig adı düğmedir.
    expect(find.bySemanticsLabel('14.\nsıradasın'), findsOneWidget);
    expect(find.bySemanticsLabel('12.450\ntoplam puanın'), findsOneWidget);
    expect(find.bySemanticsLabel('Gümüş Lig'), findsOneWidget);
    expect(find.text('Sıralama'), findsOneWidget);
    expect(find.text('Genel'), findsOneWidget);
    expect(find.text('İlçem'), findsOneWidget);
    // Kaldırılanlar: podyum etiketi, arkadaşlar, bölge başlıkları.
    for (final t in ['Arkadaşlar', 'Güvenli bölge', 'Sen', 'Senin ligin']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    // Sınırlar tam yerinde: 10. sıranın altında ve 13. sıranın üstünde.
    double y(Finder f) => tester.getCenter(f).dy;
    Finder row(int rank) => find.byWidgetPredicate((w) => w is LeagueRow && w.entry.rank == rank, skipOffstage: false);
    final up = find.text("İlk 10 Altın Lig'e çıkar", skipOffstage: false);
    final down = find.text("Son 3 Bronz Lig'e düşer", skipOffstage: false);
    expect(y(up), allOf(greaterThan(y(row(10))), lessThan(y(row(11)))));
    expect(y(down), allOf(greaterThan(y(row(12))), lessThan(y(row(13)))));
    await tester.ensureVisible(row(14));
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp(r'^14\. sıra, Ayşe Y\. \(Sen\), bu hafta 5\.600 BUAN$')), findsOneWidget);
  });

  testWidgets('ligler lig adından açılır; başka lig salt okunur, kendi ligine dönülür', (tester) async {
    await pump(tester, balance: 12450);
    await tester.tap(find.text('Gümüş Lig'));
    await settle(tester);
    for (final name in names.values) {
      expect(find.widgetWithText(ListTile, '$name Lig'), findsOneWidget);
    }
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Gümüş Lig'), matching: find.text('Senin ligin')), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Altın Lig'));
    await settle(tester);
    expect(find.textContaining('izliyorsun'), findsOneWidget);
    expect(find.text("İlk 10 Elmas Lig'e çıkar", skipOffstage: false), findsOneWidget);
    expect(find.text('toplam puanın'), findsNothing);
    expect(find.text('İlçem'), findsNothing);

    await tester.tap(find.text('Kendi ligime dön'));
    await settle(tester);
    expect(find.textContaining('izliyorsun'), findsNothing);
    expect(inCard('14.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('İlçem: yalnız liste değişir, kart Genel sırada kalır', (tester) async {
    await pump(tester, balance: 12450);
    await tester.tap(find.text('İlçem'));
    await settle(tester);
    expect(find.byType(LeagueRow, skipOffstage: false), findsNWidgets(3));
    expect(find.text('Nilüfer'), findsWidgets);
    expect(inCard('14.'), findsOneWidget);
    expect(find.byType(LeagueZoneLine, skipOffstage: false), findsNothing);
  });

  testWidgets('toplam puan okunamazsa yazılmaz', (tester) async {
    await pump(tester);
    expect(find.text('toplam puanın'), findsNothing);
    expect(inCard('5.600'), findsOneWidget);
  });

  testWidgets('boş lig hata ya da davet metni göstermez', (tester) async {
    await pump(tester, dark: true);
    await pick(tester, 'Efsane');
    expect(find.text('Bu ligde bu hafta henüz kimse yok.'), findsOneWidget);
    expect(find.text('Kendi ligime dön'), findsOneWidget);
    expect(find.textContaining('davet et'), findsNothing);
  });

  testWidgets('başka lig açılamazsa kart kalır, kendi ligine dönülür', (tester) async {
    await pump(tester, failing: 3);
    await pick(tester, 'Altın');
    expect(find.text('Tekrar dene'), findsOneWidget);
    expect(inCard('Altın Lig'), findsOneWidget);
    await tester.tap(find.text('Kendi ligime dön'));
    await settle(tester);
    expect(inCard('14.'), findsOneWidget);
  });

  testWidgets('katılmayan: karttan katılım penceresi; katılınca pencere kapanır, sırası görünür', (tester) async {
    final repo = await pump(tester, join: BuanLeagueJoin.notJoined);
    expect(find.text('İlçem'), findsNothing);
    expect(find.byType(LeagueMembershipCard, skipOffstage: false), findsNothing);
    await tester.tap(find.text('Lige katıl'));
    await settle(tester);
    expect(find.byType(LeagueJoinForm), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await settle(tester);
    final submit = find.descendant(of: find.byType(LeagueJoinForm), matching: find.text('Lige katıl')).last;
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await settle(tester);
    verify(() => repo.joinLeague(districtId: 'dst-nilufer')).called(1);
    expect(find.byType(LeagueJoinForm), findsNothing);
    expect(inCard('14.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kalan süre tek birimle yazar', (tester) async {
    final now = DateTime(2026, 12, 21, 12);
    for (final (left, text) in [
      (const Duration(days: 3, hours: 20), '3 gün kaldı'),
      (const Duration(hours: 5, minutes: 40), '5 saat kaldı'),
      (const Duration(minutes: 12), '12 dakika kaldı'),
      (const Duration(seconds: 20), '1 dakika kaldı'),
      (Duration.zero, 'Hafta bitti'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SeasonCountdown(key: ValueKey(text), endsAt: now.add(left), color: Colors.black, now: () => now),
        ),
      );
      await tester.pump();
      expect(find.text(text), findsOneWidget);
    }
  });

  // 360 px genişlik; 1.2 = Kolay görünüm. Genişlik ölçüldüğü için gerçek yazı tipleri yüklenir (test yazısı kare harflidir).
  for (final scale in [1.0, 1.2]) {
    testWidgets('sıra, bu hafta ve toplam aynı satırda, etiketler bölünmez ($scale)', (tester) async {
      await tester.runAsync(() async {
        for (final (family, files) in [
          (AppFonts.display, ['Baloo2-800']),
          (AppFonts.body, ['Nunito-700', 'Nunito-800', 'Nunito-900']),
        ]) {
          final loader = FontLoader(family);
          for (final f in files) {
            loader.addFont(File('assets/fonts/$f.ttf').readAsBytes().then(ByteData.sublistView));
          }
          await loader.load();
        }
      });
      await pump(tester, scale: scale, balance: 1234567);
      final labels = [for (final t in ['sıradasın', 'bu hafta', 'toplam puanın']) tester.getRect(inCard(t))];
      expect({for (final r in labels) r.top.round()}, hasLength(1));
      expect({for (final r in labels) r.height.round()}, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final scale in [1.6, 2.0]) {
    testWidgets('büyük yazıda taşmaz ($scale)', (tester) async {
      await pump(tester, scale: scale, balance: 1234567);
      expect(inCard('1.234.567'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await pick(tester, 'Altın');
      expect(find.textContaining('izliyorsun'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

/// Geri sayım sürdüğü için `pumpAndSettle` bitmez.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

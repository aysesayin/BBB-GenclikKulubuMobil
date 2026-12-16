import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/games_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view/games_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_cards.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements GamesRepository {}

/// Oyun listesi: oyundan dönünce hak/puan tazelenir; hak bittiyse yenilenme anı kartta.
void main() {
  late _Repo repo;
  const word = Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', kind: GameKind.dailyWord, reward: 100, playsPerDay: 1, playsLeft: 1);

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() async {
    repo = _Repo();
    when(() => repo.tournament()).thenAnswer((_) async => const Success(null));
    await sl.reset();
    sl.registerSingleton<GamesRepository>(repo);
  });

  tearDown(() => sl.reset());

  testWidgets('oyundan dönünce liste yenilenir: kart yeni hakkı gösterir, sonraki açılışa güncel oyun gider', (t) async {
    final n = DateTime.now();
    final tomorrow = DateTime(n.year, n.month, n.day + 1);
    var played = false;
    when(() => repo.games()).thenAnswer((_) async => Success([if (played) word.copyWith(playsLeft: 0, nextAvailableAt: tomorrow) else word]));
    final extras = <Object?>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const GamesView()),
        GoRoute(
          path: GameRoutes.dailyWord,
          builder: (c, s) {
            extras.add(s.extra);
            return Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    played = true;
                    c.pop();
                  },
                  child: const Text('bitti'),
                ),
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Bugün 1/1 hak'), findsOneWidget);

    await t.tap(find.text('Günün Kelimesi'));
    await t.pumpAndSettle();
    await t.tap(find.text('bitti'));
    await t.pumpAndSettle();

    verify(() => repo.games()).called(2);
    expect(find.text('Bugün 0/1 hak'), findsOneWidget);
    expect(find.text('Yeni hak: yarın'), findsOneWidget);

    await t.tap(find.text('Günün Kelimesi'));
    await t.pumpAndSettle();
    expect((extras.last! as Game).playsLeft, 0, reason: 'eski Game extra olarak gitmez');
  });

  group('yenilenme metni', () {
    final l = lookupAppLocalizations(const Locale('tr'));
    final now = DateTime(2026, 12, 7, 10);
    final empty = word.copyWith(playsLeft: 0);

    test('bugün → saat, sonraki günler → gün; hak varken, puansız/sınırsızda ya da an geçmişse yok', () {
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 7, 21)), now: now), 'Yeni hak: 21:00');
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 8)), now: now), 'Yeni hak: yarın');
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 10, 9)), now: now), 'Yeni hak: 3 gün sonra');
      final at = DateTime(2026, 12, 8);
      expect(gameNextPlayText(l, empty, now: now), isNull);
      expect(gameNextPlayText(l, word.copyWith(nextAvailableAt: at), now: now), isNull, reason: 'hak var');
      expect(gameNextPlayText(l, empty.copyWith(reward: 0, nextAvailableAt: at), now: now), isNull, reason: 'puansız');
      expect(gameNextPlayText(l, empty.copyWith(playsPerDay: null, nextAvailableAt: at), now: now), isNull, reason: 'sınırsız');
      expect(gameNextPlayText(l, empty.copyWith(nextAvailableAt: DateTime(2026, 12, 7, 9)), now: now), isNull, reason: 'geçmiş');
    });

    test('hak satırı görevin dönemini söyler: bugün, bu hafta, bu ay; takvime oturmayanda dönemsiz', () {
      expect(l.gamePlaysLeft(1, 1, GamePeriod.day.name), 'Bugün 1/1 hak');
      expect(l.gamePlaysLeft(0, 1, GamePeriod.week.name), 'Bu hafta 0/1 hak');
      expect(l.gamePlaysLeft(2, 4, GamePeriod.month.name), 'Bu ay 2/4 hak');
      expect(l.gamePlaysLeft(1, 1, GamePeriod.other.name), '1/1 hak');
      final en = lookupAppLocalizations(const Locale('en'));
      expect(en.gamePlaysLeft(0, 1, GamePeriod.week.name), '0/1 plays this week');
    });
  });
}

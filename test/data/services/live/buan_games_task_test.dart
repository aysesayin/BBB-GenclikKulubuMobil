import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_games_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_tabs_header.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/task_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/games/frame/frame_test_app.dart';

/// 13 oyun görevi BU'AN listesinde tek satır: "Oyna Kazan".
void main() {
  Map<String, dynamic> gorev(String kod, {String tur = 'OYUN', String durum = 'YAPILABILIR', int tutar = 5, String grup = 'GUNLUK'}) => {
    'kod': kod,
    'tur': tur,
    'ad': kod,
    'grup': grup,
    'tutar': tutar,
    'siklikTuru': 'N_GUNDE_BIR',
    'siklikDegeri': 1,
    'onayGerekir': false,
    'metinGerekir': false,
    'kisiDurumu': durum,
    'donemHakki': 1,
    'donemdeTamamlanan': durum == 'TAMAMLANDI' ? 1 : 0,
    if (durum == 'TAMAMLANDI') 'sonrakiZaman': '2026-12-30T21:00:00Z',
  };
  final codes = [for (final g in LiveGamesService.catalog) GameIds.taskCodeOf(g.id)];
  List<BuanTask> tasksOf(List<Map<String, dynamic>> rows) => [for (final g in BuanMappers.groups(rows)) ...g.tasks];

  test('13 oyun tek satır, ilk oyunun yerinde; ödül 5–65; kaldırılan turun kuralları listede yok', () {
    final list = tasksOf([
      gorev('gunluk-sans', tur: 'SANS'),
      for (final c in codes) gorev(c),
      gorev('oyun-gunun-turu', tutar: 15),
      gorev('oyun-haftalik-tur', tutar: 95, grup: 'HAFTALIK'),
      gorev('davet', tur: 'DAVET'),
    ]);
    expect(list.map((t) => t.id), ['gunluk-sans', GameIds.allGamesTask, 'davet']);
    final t = list[1];
    expect((t.type, t.status, t.points, t.pointsMax, t.progress), (BuanTaskType.games, BuanTaskStatus.available, 5, 65, null));
    expect(BuanMappers.homeTask(t).link.type, 'games');
  });

  test('puan alındıkça kalan tutar ve ilerleme; hepsi alınınca yarına kadar kilitli', () {
    final some = tasksOf([
      for (final (i, c) in codes.indexed) gorev(c, durum: i < 3 ? 'TAMAMLANDI' : 'YAPILABILIR'),
    ]).single;
    expect((some.status, some.points, some.pointsMax), (BuanTaskStatus.available, 5, 50));
    expect(some.progress, closeTo(3 / 13, .001));
    final all = tasksOf([for (final c in codes) gorev(c, durum: 'TAMAMLANDI')]).single;
    expect((all.status, all.lock), (BuanTaskStatus.locked, BuanTaskLock.limit));
    expect(all.availableAt, isNotNull);
  });

  test('puanı açık oyun yoksa satır yok', () {
    expect(tasksOf([gorev('oyun-gunun-turu'), gorev('gunluk-sans', tur: 'SANS')]).map((t) => t.id), ['gunluk-sans']);
  });

  testWidgets('kartın adı ve alt yazısı uygulamanın dilinde', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = UiPrefsController(await CacheStore.create());
    final task = tasksOf([for (final c in codes) gorev(c)]).single;
    for (final (locale, title) in [(const Locale('tr'), 'Oyna Kazan'), (const Locale('en'), 'Play and earn')]) {
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: prefs,
          child: frameTestApp(Scaffold(body: TaskCard(task: task, onTap: () {})), locale: locale),
        ),
      );
      await t.pumpAndSettle();
      final l = t.element(find.byType(TaskCard)).l10n;
      expect(buanTaskTitle(l, task.title), title);
      expect(find.text(title), findsOneWidget);
      expect(find.text(l.gameDayHint), findsOneWidget);
    }
  });
}

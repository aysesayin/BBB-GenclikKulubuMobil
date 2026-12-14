import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/catalog/catalog.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/catalog_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/catalog/view/calendar_view.dart';
import 'package:bbb_genclik_kulubu_app/features/catalog/widgets/trainer_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../events/discover_test_app.dart';

class _MockCatalog extends Mock implements CatalogRepository {}

void main() {
  setUpAll(() => registerFallbackValue(DateTime(2000)));

  late _MockCatalog repo;
  final today = DateTime.now();
  final d0 = DateTime(today.year, today.month, today.day);
  DateTime at(int h) => DateTime(d0.year, d0.month, d0.day, h);

  setUp(() {
    repo = _MockCatalog();
    sl.registerSingleton<CatalogRepository>(repo);
    when(() => repo.calendar(date: any(named: 'date'))).thenAnswer(
      (_) async => Success([
        CalendarDay(
          date: d0,
          specialDayNote: 'Gençlik Haftası',
          sessions: [
            CalendarSession(
              id: 's1',
              programId: 'p1',
              programName: 'Yüzme Başlangıç Grubu (8–12 yaş) — uzun program adı taşma denemesi',
              startsAt: at(9),
              endsAt: at(10),
              categoryName: 'Yüzme',
              capacity: 12,
              remaining: 3,
              price: 250,
              status: 'ACIK',
              sellable: true,
            ),
            CalendarSession(id: 's2', programId: 'e1', programName: 'Bilim Şenliği', startsAt: at(14), endsAt: at(17), status: 'DOLU', capacity: 50, isEvent: true),
          ],
        ),
      ]),
    );
    when(() => repo.trainer('e1')).thenAnswer(
      (_) async => const Success(TrainerProfile(id: 'e1', title: 'Yüzme Antrenörü', expertise: 'Çocuk yüzme', bio: 'Deneyimli.', rating: 4.6)),
    );
  });

  tearDown(() => sl.reset());

  for (final (size, dark) in [(const Size(393, 852), false), (const Size(360, 800), true)]) {
    testWidgets('takvim ${size.width.toInt()} ${dark ? 'koyu' : 'açık'} taşmadan çizilir', (tester) async {
      await pumpDiscoverScreen(tester, const CalendarView(), size: size, dark: dark);
      expect(find.text('Takvim'), findsOneWidget);
      expect(find.text('Özel gün · Gençlik Haftası'), findsOneWidget);
      expect(find.text('3/12 yer · ₺250'), findsOneWidget);
      expect(find.text('Dolu · Ücretsiz'), findsOneWidget);
    });
  }

  testWidgets('eğitmen kartı çizilir', (tester) async {
    await pumpDiscoverScreen(
      tester,
      Builder(builder: (context) => Center(child: TextButton(onPressed: () => TrainerSheet.show(context, 'e1'), child: const Text('aç')))),
      size: const Size(360, 800),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(find.text('Yüzme Antrenörü'), findsOneWidget);
    expect(find.text('Ortalama puan 4.6'), findsOneWidget);
    expect(find.text('Çocuk yüzme'), findsOneWidget);
  });
}

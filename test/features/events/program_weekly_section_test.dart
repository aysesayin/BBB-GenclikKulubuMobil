import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart' show Gender;
import 'package:bbb_genclik_kulubu_app/features/events/view_model/weekly_program.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/program_weekly_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'discover_test_app.dart';

EventDetail _program({
  List<ApplicationGroup> groups = const [],
  List<int> days = const [],
  DateTime? startsAt,
  DateTime? endsAt,
  bool sessionSale = false,
  List<SessionPattern> pattern = const [],
}) =>
    EventDetail(
      id: 'prg-1',
      title: 'Yüzme Kursu',
      categoryId: 'spor',
      categoryLabel: 'Spor',
      startsAt: startsAt ?? DateTime(2026, 10, 1),
      endsAt: endsAt,
      capacity: 20,
      attendeeCount: 18,
      days: days,
      groups: groups,
      sessionSale: sessionSale,
      sessionPattern: pattern,
    );

const _evening = ApplicationGroup(id: 'g-aksam', name: 'Akşam', days: [4, 2], start: '18:00', end: '19:00', left: 3);
const _morning = ApplicationGroup(id: 'g-sabah', name: 'Sabah', days: [2], start: '09:00', end: '10:00', waitlistOpen: true);
const _single = ApplicationGroup(id: 'g-tek', name: 'Tek gün', start: '10:00', end: '11:00', left: 5);

void main() {
  group('WeeklyProgram.rows (site haftalikProgram ile aynı kaynak)', () {
    test('gruplar: tek tarihli grup girmez; saat sırası; günler tekrarsız sıralı', () {
      final rows = WeeklyProgram.rows(_program(groups: const [_evening, _single, _morning]));
      expect(rows.map((r) => r.id), ['g-sabah', 'g-aksam']);
      expect(rows.last.days, [2, 4]);
      expect((rows.first.left, rows.first.waitlistOpen), (0, true));
    });

    test('grup yoksa programın günleri ve saati; saat yoksa satır yok', () {
      final rows = WeeklyProgram.rows(
        _program(days: [5, 1], startsAt: DateTime(2026, 10, 1, 17, 30), endsAt: DateTime(2026, 12, 1, 18, 30)),
      );
      expect(rows.single.days, [1, 5]);
      expect((rows.single.start, rows.single.end, rows.single.left), ('17:30', '18:30', 2));
      expect(WeeklyProgram.rows(_program(days: [1])), isEmpty);
      expect(WeeklyProgram.rows(_program()), isEmpty);
    });

    test('seansla satılan program: seans düzeni satırları; karma satırda cinsiyet yok, kalan yer yazılmaz', () {
      // Site haftalikProgram.test.ts örneği: kort kiralamada programın kendi gün/saati (Salı 08:00–22:00) kullanılmaz.
      final rows = WeeklyProgram.rows(
        _program(
          sessionSale: true,
          days: [2],
          startsAt: DateTime(2026, 10, 1, 8),
          endsAt: DateTime(2026, 12, 1, 22),
          pattern: const [
            SessionPattern(days: [7, 6], start: '10:00', end: '11:00', gender: Gender.female),
            SessionPattern(days: [1, 2, 3, 4, 5], start: '08:00', end: '09:00'),
            SessionPattern(start: '12:00', end: '13:00'),
          ],
        ),
      );
      expect(rows.map((r) => (r.start, r.end, r.gender, r.left)), [('08:00', '09:00', null, null), ('10:00', '11:00', Gender.female, null)]);
      expect(rows.last.days, [6, 7]);
    });

    test('seansla satılan programda düzen boşsa programın gün/saati; dönemlik programda düzen kullanılmaz', () {
      final empty = WeeklyProgram.rows(_program(sessionSale: true, days: [2], startsAt: DateTime(2026, 10, 1, 8), endsAt: DateTime(2026, 12, 1, 22)));
      expect((empty.single.id, empty.single.start, empty.single.left), ('program', '08:00', null));
      final termly = WeeklyProgram.rows(
        _program(days: [2], startsAt: DateTime(2026, 10, 1, 8), endsAt: DateTime(2026, 12, 1, 9), pattern: const [SessionPattern(days: [1], start: '10:00', end: '11:00')]),
      );
      expect(termly.single.id, 'program');
    });

    test('gün gün liste: ders olan günler, her günde saat sırası', () {
      final days = WeeklyProgram.byDay(WeeklyProgram.rows(_program(groups: const [_evening, _morning])));
      expect(days.map((d) => d.weekday), [2, 4]);
      expect(days.first.rows.map((r) => r.id), ['g-sabah', 'g-aksam']);
    });
  });

  group('ProgramWeeklySection', () {
    Future<void> pump(WidgetTester tester) async {
      var open = false;
      await pumpDiscoverScreen(
        tester,
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ProgramWeeklySection(
                event: _program(groups: const [_evening, _morning]),
                open: open,
                onToggle: () => setState(() => open = !open),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('kapalı başlar; düğmeyle açılır, "Haftalık programı gizle" ile kapanır; durum ekran okuyucuya gider', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('Haftalık program'), findsOneWidget);
      expect(find.text('Programı haftalık olarak görmek için tıklayın'), findsOneWidget);
      expect(find.text('Akşam'), findsNothing);
      expect(
        tester.getSemantics(find.text('Programı haftalık olarak görmek için tıklayın')),
        containsSemantics(label: 'Programı haftalık olarak görmek için tıklayın', isButton: true, hasExpandedState: true, isExpanded: false),
      );

      await tester.tap(find.text('Programı haftalık olarak görmek için tıklayın'));
      await tester.pumpAndSettle();
      expect(find.text('Haftalık programı gizle'), findsOneWidget);
      expect(find.text('Salı'), findsOneWidget);
      expect(find.text('Perşembe'), findsOneWidget);
      expect(find.text('Akşam'), findsNWidgets(2));
      expect(find.text('09:00–10:00'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Haftalık programı gizle')),
        containsSemantics(label: 'Haftalık programı gizle', isButton: true, hasExpandedState: true, isExpanded: true),
      );

      await tester.tap(find.text('Haftalık programı gizle'));
      await tester.pumpAndSettle();
      expect(find.text('Akşam'), findsNothing);
      semantics.dispose();
    });

    testWidgets('satır yoksa çizilmez', (tester) async {
      await pumpDiscoverScreen(
        tester,
        Scaffold(body: ProgramWeeklySection(event: _program(), open: false, onToggle: () {})),
      );
      expect(find.text('Haftalık program'), findsNothing);
    });
  });
}

import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/features/services/session_priority.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionPriority.of (site basvuruOnceligi ile aynı)', () {
    test('uygun ve açık → 0, uygun dolu bekleme açık → 1, diğerleri → 2', () {
      expect(SessionPriority.of(const SessionFit(open: true, waitlist: false)), SessionPriority.open);
      expect(SessionPriority.of(const SessionFit(open: true, waitlist: true)), SessionPriority.open);
      expect(SessionPriority.of(const SessionFit(open: false, waitlist: true)), SessionPriority.waitlist);
      expect(SessionPriority.of(const SessionFit(open: false, waitlist: false)), SessionPriority.unavailable);
      // Kişiye uygun değilse boş yer de bekleme de fark etmez.
      expect(SessionPriority.of(const SessionFit(fits: false, open: true, waitlist: true)), SessionPriority.unavailable);
    });

    test('seçilebilir: 0 ve 1', () {
      expect(SessionPriority.values.where((p) => p.selectable), [SessionPriority.open, SessionPriority.waitlist]);
      expect(SessionPriority.values.map((p) => p.index), [0, 1, 2]);
    });
  });

  group('byPriority', () {
    SessionFit fit(String s) => switch (s[0]) {
      'a' => const SessionFit(open: true, waitlist: false),
      'b' => const SessionFit(open: false, waitlist: true),
      'u' => const SessionFit(fits: false, open: true, waitlist: false),
      _ => const SessionFit(open: false, waitlist: false),
    };

    test('öncelik sırası; aynı öncelikte gelen sıra korunur (kararlı)', () {
      final input = ['d1', 'b1', 'a1', 'u1', 'a2', 'b2', 'd2', 'a3'];
      expect(byPriority(input, fit), ['a1', 'a2', 'a3', 'b1', 'b2', 'd1', 'u1', 'd2']);
      expect(input.first, 'd1', reason: 'girdi değişmez');
    });

    test('önce sıralanır, sonra kısaltılır', () {
      final many = [for (var i = 0; i < 6; i++) 'd$i', 'a0'];
      expect(byPriority(many, fit).take(3), ['a0', 'd0', 'd1']);
    });

    test('boş liste', () => expect(byPriority(const <String>[], fit), isEmpty));

    test('grup: kalanKontenjan > 0 açık, beklemeListesiAcikMi bekleme', () {
      const open = ApplicationGroup(id: 'o', name: 'O', left: 2);
      const wait = ApplicationGroup(id: 'w', name: 'W', waitlistOpen: true);
      const full = ApplicationGroup(id: 'f', name: 'F');
      expect(byPriority([full, wait, open], SessionFit.group).map((g) => g.id), ['o', 'w', 'f']);
      expect(
        byPriority([full, wait, open], (g) => SessionFit.group(g, fits: g.id != 'o')).map((g) => g.id),
        ['w', 'f', 'o'],
      );
    });
  });
}

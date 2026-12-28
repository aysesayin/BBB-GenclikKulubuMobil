import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/test_card.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'payment_fakes.dart';

void main() {
  test('sıra: ilk basış ilk kart, sonra sıradaki, altıncıdan sonra başa döner', () {
    expect(TestCard.cards, hasLength(6));
    final order = <int>[];
    int? i;
    for (var n = 0; n < 8; n++) {
      i = TestCard.next(i);
      order.add(i);
    }
    expect(order, [0, 1, 2, 3, 4, 5, 0, 1]);
    expect(TestCard.cards.first.number, '4938 4101 5770 5591');
    expect(TestCard.cards.last.number, '6501 7001 2215 3568');
  });

  test('her test kartı formun doğrulamasından geçer (Luhn, son kullanma, CVV, ad)', () {
    final vm = PaymentViewModel(
      FakePaymentRepository(),
      request: const PaymentRequest(registrationId: 'k1', amount: 120),
      now: () => DateTime(2026, 12, 5),
    );
    for (final c in TestCard.cards) {
      expect(vm.validate(CardDraft(number: c.number, expiry: c.expiry, cvv: c.cvv, holder: TestCard.holder)), isEmpty, reason: c.number);
    }
    vm.dispose();
  });
}

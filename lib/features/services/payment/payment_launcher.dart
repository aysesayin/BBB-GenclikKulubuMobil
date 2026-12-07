import 'package:go_router/go_router.dart';

import '../../../core/router/navigator_keys.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/services/payment.dart';
import '../../../data/services/cart_payment_launcher.dart';

/// Ödeme ekranını ([Routes.payment]) kök navigator'da açar ve kapanınca sonucunu döner. Geri tuşuyla çıkılırsa
/// [PaymentOutcome.cancelled]: kayıt süresi dolana kadar ödeme bekler.
class ScreenPaymentLauncher implements PaymentLauncher {
  const ScreenPaymentLauncher();

  @override
  Future<PaymentResult> pay(PaymentRequest request) async {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return const PaymentResult(PaymentOutcome.failed);
    final r = await GoRouter.of(context).push<PaymentResult>(Routes.payment, extra: request);
    return r ?? const PaymentResult(PaymentOutcome.cancelled);
  }
}

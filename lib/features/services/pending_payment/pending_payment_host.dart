import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/router/top_location.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/services/application.dart';
import '../../../data/repositories/application_repository.dart';
import '../../../data/services/cart_payment_launcher.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/payment_notice.dart';
import 'view_model/pending_payments_view_model.dart';
import 'widgets/pending_payment_sheet.dart';
import 'widgets/pending_payment_strip.dart';

/// Kabuğun gövdesi: ödeme bekleyen başvuru ya da yer teklifi varsa üstte şerit ([PendingPaymentStrip]), altında sekme
/// içeriği.
/// Şerit durum çubuğunun alanını da kaplar; o zaman içerik üst boşluğu olmadan çizilir (sayfalar şeridin altından
/// başlar). Ağaç yapısı şerit gelip gidince değişmez: sekmelerin durumu korunur.
class PendingPaymentHost extends StatefulWidget {
  const PendingPaymentHost({super.key, required this.child});

  final Widget child;

  @override
  State<PendingPaymentHost> createState() => _PendingPaymentHostState();
}

class _PendingPaymentHostState extends State<PendingPaymentHost> {
  late final PendingPaymentsViewModel _vm;
  late final AppLifecycleListener _lifecycle;
  GoRouterDelegate? _delegate;
  String? _location;

  @override
  void initState() {
    super.initState();
    final session = sl<SessionController>();
    _vm = PendingPaymentsViewModel(
      sl<ApplicationRepository>(),
      payment: sl<PaymentLauncher>(),
      session: session,
      // Çocuk oturumunda ödeme veliye ait: bekleyen ödeme okunmaz, şerit çizilmez.
      signedIn: () => session.isAuthenticated && !(sl.isRegistered<ChildAccessController>() && sl<ChildAccessController>().isChild),
    )..start();
    _lifecycle = AppLifecycleListener(onResume: _vm.onResume);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final delegate = GoRouter.of(context).routerDelegate;
    if (delegate == _delegate) return;
    _delegate?.removeListener(_onRoute);
    _delegate = delegate..addListener(_onRoute);
    _onRoute();
  }

  void _onRoute() {
    final location = topLocation(_delegate!.currentConfiguration).path;
    if (location == _location) return;
    final previous = _location;
    _location = location;
    _vm.onLocation(previous, location);
    if (mounted && PendingPaymentsViewModel.hiddenOn(previous) != PendingPaymentsViewModel.hiddenOn(location)) setState(() {});
  }

  Future<void> _pay(Application app) async {
    final attempt = await _vm.pay(app);
    // Ödemeden çıkıldıysa kayıt şeritte "ödeme bekliyor" olarak kalır; ileti gerekmez (Başvurularım'daki gibi).
    if (attempt == null || attempt.kind == PaymentOutcome.cancelled || !mounted) return;
    final l = context.l10n;
    if (attempt.kind == PaymentOutcome.success) {
      PaymentNotice.show(context, tone: PaymentNoticeTone.success, title: l.svcPayDoneTitle, body: l.svcPaySuccess);
      return;
    }
    final text = switch (attempt.kind) {
      PaymentOutcome.success => l.svcPaySuccess,
      PaymentOutcome.pending => l.svcPayPending,
      PaymentOutcome.failed || PaymentOutcome.cancelled =>
        attempt.message ?? (attempt.error == null ? l.svcPayFailed : errorMessageOf(context, attempt.error!)),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _openList() => context.go(Routes.applications);

  void _openSheet(Application app) => PendingPaymentSheet.show(
    context,
    vm: _vm,
    app: app,
    onPay: () => _pay(app),
    onList: _openList,
  );

  @override
  void dispose() {
    _delegate?.removeListener(_onRoute);
    _lifecycle.dispose();
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, child) {
      final task = _vm.first;
      final app = task?.application;
      final show = task != null && !PendingPaymentsViewModel.hiddenOn(_location) && !ChildAccessScope.of(context).isChild;
      return Column(
        children: [
          if (show)
            PendingPaymentStrip(
              vm: _vm,
              onPay: () => app == null ? null : _pay(app),
              onOpen: () => app == null ? null : _openSheet(app),
              onList: _openList,
            )
          else
            const SizedBox.shrink(),
          Expanded(
            child: MediaQuery.removePadding(context: context, removeTop: show, child: child!),
          ),
        ],
      );
    },
    child: widget.child,
  );
}

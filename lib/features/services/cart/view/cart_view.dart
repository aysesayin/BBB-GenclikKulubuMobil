import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/live_features.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/payment_notice.dart';
import '../../apply/widgets/apply_parts.dart';
import '../../widgets/card_brands.dart';
import '../../widgets/document_review_notice.dart';
import '../../widgets/registration_result_sheet.dart';
import '../../widgets/svc_format.dart';
import '../view_model/cart_view_model.dart';
import '../widgets/cart_sections.dart';
import '../widgets/cart_totals.dart';
import '../widgets/coupon_code.dart';
import '../widgets/hold_timer_card.dart';

/// H3 · Satın al (tam ekran, tek kayıt): 5 dk rezerv sayacı, indirim/kupon, toplamlar, 3D Secure ödeme.
class CartView extends StatelessWidget {
  const CartView({super.key, @visibleForTesting this.createViewModel});

  /// Testlerde sahte repository / saat ile VM kurmak için.
  final CartViewModel Function()? createViewModel;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) =>
            (createViewModel?.call() ??
                  CartViewModel(
                    sl<CartRepository>(),
                    payment: sl<PaymentLauncher>(),
                    autoDiscounts: LiveFeatures.on(LiveDomain.services),
                  ))
              ..load(),
        child: const _Body(),
      );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with WidgetsBindingObserver {
  /// Sayaç kartı kaydırılıp ağaçtan çıksa bile süre bitişi denetlenir.
  Timer? _expiryTimer;

  /// Son görülen sayaç evresi: "az kaldı" / "doldu" geçişi bir kez duyurulur.
  HoldPhase? _phase;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _expiryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final vm = context.read<CartViewModel>()..checkExpiry();
      _announcePhase(vm.phase);
    });
  }

  /// Süre azalınca ve dolunca ekran okuyucuya bir kez söylenir (WCAG 4.1.3); ilk evre (sayfa açılışı) söylenmez,
  /// kartın etiketinde zaten var.
  void _announcePhase(HoldPhase phase) {
    final prev = _phase;
    _phase = phase;
    if (prev == null || prev == phase) return;
    final l = context.l10n;
    if (phase == HoldPhase.low && prev == HoldPhase.active) context.announce('${l.svcHoldLowTitle} ${l.svcHoldLowSub}');
    if (phase == HoldPhase.expired) context.announce('${l.svcHoldExpiredTitle}. ${l.svcHoldExpiredSub}');
  }

  /// Kupon kodu sayfası; kod uygulanınca indirim ekran okuyucuya söylenir (WCAG 4.1.3).
  Future<void> _addCoupon(CartViewModel vm) async {
    final ok = await CouponCodeSheet.show(context, onApply: vm.applyCouponCode);
    if (ok != true || !mounted) return;
    context.announce(context.l10n.a11yServicesCouponApplied(SvcFmt.price(context, vm.couponCodeAmount)));
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) context.read<CartViewModel>().resync();
  }

  void _reselect() {
    final nav = GoRouter.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.go(Routes.pools);
    }
  }

  Future<void> _pay(CartViewModel vm) async {
    final l = context.l10n;
    final waitlistOnly = vm.allWaitlist;
    final free = vm.noPayment;
    final program = vm.cart?.items.firstOrNull?.title ?? '';
    final o = await vm.checkout();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Veli eşliği: öteki kaydın ödemesi kaldıysa kullanıcı bilmeli (süre dolunca ikisi birlikte iptal edilir).
    final more = o.unpaidLeft ? l.svcPayMoreDue : null;
    switch (o.kind) {
      // Belge incelemesi (sunucunun onay yanıtı): ödeme alınmadı, belgeler uygun bulununca açılır.
      case PaymentOutcome.success when o.documentReview:
        Haptics.medium();
        showDocumentReviewNotice(context, program: program, paid: o.paymentAfterReview);
        context.go(Routes.applications);
      case PaymentOutcome.success:
        Haptics.medium();
        // Ücretsiz kayıt ve yedek liste: sonuç sayfası kapanınca Başvurularım'a geçilir. Ücretli akış bildirimle sürer.
        if (waitlistOnly || free) {
          await showRegistrationResult(
            context,
            kind: waitlistOnly ? RegistrationResultKind.waitlist : RegistrationResultKind.done,
            program: program,
            free: free,
          );
          if (!mounted) return;
        } else {
          PaymentNotice.show(context, tone: PaymentNoticeTone.success, title: l.svcPayDoneTitle, body: l.svcPaySuccess);
        }
        context.go(Routes.applications);
      case PaymentOutcome.pending:
        messenger.showSnackBar(SnackBar(content: Text([l.svcPayPending, ?more].join(' '))));
        context.go(Routes.applications);
      case PaymentOutcome.cancelled:
        messenger.showSnackBar(SnackBar(content: Text([l.svcPayCancelled, ?more].join(' '))));
        context.go(Routes.applications);
      case PaymentOutcome.failed:
        // Onay geçtiyse ekran Başvurularım'a gider: "tekrar dener misin" değil, ödemenin orada olduğu söylenir.
        // Ödeme başlatılamadıysa kaydın oluştuğu sunucunun gerekçesinden önce gelir (gerekçe çoğu zaman genel hata).
        final text = o.notStarted
            ? [l.svcPayNotStarted, ?o.message].join(' ')
            : o.message ?? switch (o.error) {
                final e? => errorMessageOf(context, e),
                null => o.confirmed ? l.svcPayNotStarted : l.svcPayFailed,
              };
        messenger.showSnackBar(SnackBar(content: Text([text, ?more].join(' '))));
        // Onay geçtiyse sepet boşalmıştır; kayıt (ya da iptali) Başvurularım'dadır.
        if (o.confirmed) context.go(Routes.applications);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CartViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final hasContent = vm.state.dataOrNull != null && (vm.expired || (vm.cart?.items.isNotEmpty ?? false));
    // Onay ve ödeme hazırlığı sürerken çıkılmaz: onayın sonucu kaybolur, sonraki seçim de süren onayın kalemini siler.
    // Geri ile çıkış (başlık ya da sistem): ödemeye geçilmediyse ayrılan yer bırakılır.
    return PopScope(
      canPop: !vm.paying,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) vm.releaseOnLeave();
      },
      child: Scaffold(
        backgroundColor: p.bg,
        bottomNavigationBar: hasContent ? _PayBar(vm: vm, onPay: () => _pay(vm), onReselect: _reselect) : null,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppBackHeader(title: vm.noPayment ? l.svcFreeTitle : l.svcPurchaseTitle, titleSize: 28),
            Expanded(
              child: ViewStateBuilder<CartData>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const _CartSkeleton(),
                empty: (_) => EmptyState(
                  title: l.svcPurchaseEmptyTitle,
                  message: l.svcPurchaseEmptyMessage,
                  ctaLabel: l.svcBrowsePools,
                  onCta: () => context.go(Routes.pools),
                ),
                builder: (context, data, {required offline}) => ListView(
                  children: [
                    if (offline) const OfflineBanner(),
                    if (vm.phase != HoldPhase.none) HoldTimerCard(vm: vm),
                    if (vm.hasWaitlist && !vm.expired)
                      ApplyNotice(
                        text: '${l.svcPurchaseWaitlistTitle}. ${l.svcPurchaseWaitlistSub}',
                        tone: NoticeTone.warning,
                        child: ApplyCheckRow(
                          label: l.svcApplyWaitlistConsent,
                          value: vm.waitlistConsent,
                          onChanged: (v) => vm.setWaitlistConsent(value: v),
                        ),
                      ),
                    for (final item in data.cart.items) CartItemCard(item: item),
                    if (!vm.expired) ...[
                      if (vm.autoDiscountNames case final names?)
                        ApplyNotice(text: l.svcDiscountAuto(names))
                      else if (!vm.autoDiscounts && data.discounts.isNotEmpty)
                        _DiscountSection(vm: vm),
                      // Kupon kodu yalnız ücretli sepette (site ile aynı); önizleme `kupon/dogrula`, kod onaylamada gider.
                      // Veli eşliğinde kod yalnız velinin kalemine uygulanır: veli ücretsizse indirim vaat edilmez.
                      if (vm.subtotal > 0 && (vm.cart?.couponItem?.price ?? 0) > 0)
                        CouponCodeRow(
                          code: vm.couponCode,
                          amount: vm.couponCodeAmount,
                          leftover: vm.couponLeftover,
                          leftoverToBalance: vm.couponLeftoverToBalance,
                          onAdd: () => _addCoupon(vm),
                          onRemove: vm.removeCouponCode,
                        ),
                      CartTotals(
                        subtotal: vm.subtotal,
                        discount: vm.discountAmount,
                        discountLines: vm.discountLines,
                        couponCode: vm.couponCodeAmount,
                        balance: vm.balanceAmount,
                        balanceToggle: vm.balanceOffered
                            ? BalanceToggle(
                                balance: data.wallet.balance,
                                used: vm.balanceAmount,
                                value: vm.useBalance,
                                onChanged: vm.paying ? null : (v) => vm.setUseBalance(value: v),
                              )
                            : null,
                        total: vm.total,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiscountSection extends StatelessWidget {
  const _DiscountSection({required this.vm});

  final CartViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(context.l10n.svcDiscountsTitle, style: AppTypography.display(19, color: p.ink))),
          const SizedBox(height: 12),
          for (final d in vm.discounts) ...[
            DiscountOptionRow(
              discount: d,
              selected: vm.discountId == d.id,
              onTap: () => d.usable ? vm.selectDiscount(d.id) : context.push(Routes.discounts),
            ),
            const SizedBox(height: 8),
          ],
          DiscountOptionRow(discount: null, selected: vm.discountId == null, onTap: () => vm.selectDiscount(null)),
        ],
      ),
    );
  }
}

class _PayBar extends StatelessWidget {
  const _PayBar({required this.vm, required this.onPay, required this.onReselect});

  final CartViewModel vm;
  final VoidCallback onPay, onReselect;

  bool get _review => vm.documentReview && !vm.allWaitlist && !vm.expired;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return StickyBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Tutarın tamamı bakiyedense kart istenmez: kart markaları yerine bunu söyleyen not.
          // Belge yüklenen kayıtta da ödeme şimdi alınmaz: ödemenin ne zaman açılacağı yazar.
          // Ücretsiz kayıtta ödeme notu da kart markaları da yok.
          if (vm.balanceCovers || (_review && !vm.noPayment))
            Text(
              _review ? l.kyiReviewPayNote : l.svcBalanceCovers,
              textAlign: TextAlign.center,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
            )
          else if (!vm.noPayment) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(AppIcons.lock, size: 14, color: p.mut, strokeWidth: 2.6),
                const SizedBox(width: 6),
                Flexible(child: Text(l.svcSecurePayment, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut))),
              ],
            ),
            const SizedBox(height: 6),
            const CardBrands(),
          ],
          const SizedBox(height: 8),
          if (vm.expired)
            AppButton(label: l.svcReselect, onPressed: onReselect)
          else if (vm.allWaitlist)
            AppButton(label: l.svcApplySubmitWaitlist, busy: vm.paying, onPressed: vm.canPay ? onPay : null)
          else if (_review)
            AppButton(label: l.kyeSubmitApplication, busy: vm.paying, onPressed: vm.canPay ? onPay : null)
          else
            AppButton(
              label: vm.balanceCovers
                  ? l.svcBalancePay
                  : vm.noPayment
                  ? l.svcFreeCta
                  : l.svcPayCta(SvcFmt.money(context, vm.total)),
              busy: vm.paying,
              onPressed: vm.canPay ? onPay : null,
            ),
        ],
      ),
    );
  }
}

class _CartSkeleton extends StatelessWidget {
  const _CartSkeleton();

  // Yatayda ve büyük yazıda iskelet taşmaz: alttan kırpılır, kaydırılmaz (WCAG 1.4.4 / 1.3.4).
  @override
  Widget build(BuildContext context) => const Shimmer(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            children: [
              SkeletonBox(height: 68, radius: 20),
              SizedBox(height: 14),
              SkeletonBox(height: 80, radius: 22),
              SizedBox(height: 24),
              SkeletonBox(height: 56, radius: 18),
              SizedBox(height: 8),
              SkeletonBox(height: 56, radius: 18),
              SizedBox(height: 18),
              SkeletonBox(height: 140, radius: 20),
            ],
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/utils/secure_screen.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/content/site_content.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../data/repositories/payment_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../../../faq/widgets/faq_section.dart';
import '../../apply/widgets/apply_parts.dart';
import '../../invoice/widgets/invoice_address_form.dart';
import '../../widgets/amount_line.dart';
import '../../widgets/card_brands.dart';
import '../../widgets/registration_summary_card.dart';
import '../../widgets/svc_format.dart';
import '../card_rules.dart';
import '../test_card.dart';
import '../view_model/payment_view_model.dart';
import '../widgets/bank_web_view.dart';
import '../widgets/payment_consent_card.dart';
import '../widgets/payment_rejection.dart';
import '../widgets/test_card_notice.dart';

typedef BankViewBuilder =
    Widget Function(
      BuildContext context,
      BankPage page, {
      required VoidCallback onReturned,
      required VoidCallback onFailed,
      required VoidCallback onReplied,
    });

/// Kart bilgileri + 3D Secure (tasarımda kart ekranı yok; Sepet ekranının dili: başlık, kart, sabit alt çubuk).
/// Kapanınca [PaymentResult] döner; geri tuşuyla çıkılırsa sonuç null (çağıran "vazgeçti" sayar).
///
/// Kart verisi yalnız bu ekranın alanlarındadır: istek yanıtlanınca ve ekrandan çıkarken silinir; ekran görüntüsü
/// engellenir ([SecureScreen]).
class PaymentView extends StatelessWidget {
  const PaymentView({
    super.key,
    required this.request,
    @visibleForTesting this.createViewModel,
    @visibleForTesting this.bankViewBuilder,
    @visibleForTesting this.showTestCard = TestCard.enabled,
  });

  final PaymentRequest request;
  final PaymentViewModel Function()? createViewModel;

  /// Testte web görünümünün yerine geçer.
  final BankViewBuilder? bankViewBuilder;

  /// Test kartı kutusu ve doldurma düğmesi; gerçek (release) sürümde [TestCard.enabled] false. Test, gerçek sürümü
  /// false ile dener.
  final bool showTestCard;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => createViewModel?.call() ?? PaymentViewModel(sl<PaymentRepository>(), request: request),
    child: _Body(bankViewBuilder: bankViewBuilder, showTestCard: showTestCard),
  );
}

class _Body extends StatefulWidget {
  const _Body({this.bankViewBuilder, required this.showTestCard});

  final BankViewBuilder? bankViewBuilder;
  final bool showTestCard;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  final _holder = TextEditingController();
  final _formScroll = ScrollController();
  bool _finished = false;

  /// Son doldurulan test kartının [TestCard.cards] sırası (null → hiç doldurulmadı).
  int? _testCard;

  /// iOS örtüsüne en son gönderilen açıklama: yalnız dil değişince yeniden gönderilir (klavye vb. her bağımlılık
  /// değişiminde değil).
  String? _coverReason;

  List<TextEditingController> get _fields => [_number, _expiry, _cvv, _holder];

  CardDraft get _draft => CardDraft(number: _number.text, expiry: _expiry.text, cvv: _cvv.text, holder: _holder.text);

  @override
  void initState() {
    super.initState();
    SecureScreen.set(on: true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final end = await context.read<PaymentViewModel>().init();
      if (end != null) _finish(end);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reason = context.l10n.svcPaySecureCover;
    if (reason == _coverReason) return;
    _coverReason = reason;
    SecureScreen.describe(reason);
  }

  @override
  void dispose() {
    SecureScreen.set(on: false);
    _formScroll.dispose();
    for (final c in _fields) {
      c
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  void _clearCard() {
    for (final c in _fields) {
      c.clear();
    }
  }

  /// Test sürümü: bankanın sıradaki test kartını alanlara yazar (sonuncudan sonra baştan), ada test adı.
  void _fillTestCard(PaymentViewModel vm) {
    final i = TestCard.next(_testCard);
    final card = TestCard.cards[i];
    _number.text = card.number;
    _expiry.text = card.expiry;
    _cvv.text = card.cvv;
    _holder.text = TestCard.holder;
    setState(() => _testCard = i);
    vm.edited(_draft);
  }

  Future<void> _submit(PaymentViewModel vm) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final end = await vm.submit(_draft, onSent: _clearCard);
    if (end != null) return _finish(end);
    // Onay notu ve metinler formun başında: aşağı kaydırılmışken görünmezdi.
    if (mounted && (vm.notice?.isConsent ?? false) && _formScroll.hasClients) _formScroll.jumpTo(0);
  }

  Future<void> _addressAdded(PaymentViewModel vm) async {
    final end = await vm.addressAdded();
    if (end != null) _finish(end);
  }

  Future<void> _reloadConsents(PaymentViewModel vm) async {
    final end = await vm.reloadConsents();
    if (end != null) _finish(end);
  }

  Future<void> _bankDone(Future<PaymentEnd?> Function() step) async {
    final end = await step();
    if (end != null) _finish(end);
  }

  /// 3D sayfasından çıkış onaylanırsa kısa yoklama: ödeme bankaya ulaşmadıysa form yeniden açılır.
  Future<void> _leaveBank(PaymentViewModel vm) async {
    final l = context.l10n;
    final leave = await AppSheet.show<bool>(
      context,
      builder: (ctx) {
        final p = ctx.palette;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l.svcBankLeaveTitle, style: AppTypography.display(24, color: p.ink))),
            const SizedBox(height: 10),
            Text(l.svcBankLeaveBody, style: AppTypography.body(15, color: p.mut, height: 1.4)),
            const SizedBox(height: 20),
            AppButton(label: l.svcBankStay, onPressed: () => Navigator.of(ctx).pop(false)),
            const SizedBox(height: 8),
            AppButton(
              label: l.svcBankLeave,
              variant: AppButtonVariant.outlineInk,
              size: AppButtonSize.medium,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );
    if (leave ?? false) await _bankDone(vm.bankClosed);
  }

  /// Redden sonra beklenirken tutma süresi doldu: kayıt kapandı, yeniden kaydolunur.
  void _holdExpired(PaymentViewModel vm) {
    if (vm.holdExpired() case final end?) _finish(end);
  }

  Future<void> _finish(PaymentEnd end) async {
    if (!mounted || _finished) return;
    _finished = true;
    if (end.reason == PaymentEndReason.expired) Haptics.error();
    final l = context.l10n;
    final dues = context.read<PaymentViewModel>().request.dues != null;
    final message = switch (end.reason) {
      PaymentEndReason.paid || PaymentEndReason.pending => null,
      PaymentEndReason.expired => l.svcPayExpired,
      PaymentEndReason.refunded => dues ? l.aidatPayRefunded : l.svcPayRefunded,
      PaymentEndReason.closed => end.serverMessage ?? (dues ? l.aidatPayDeclined : l.svcPayClosed),
      PaymentEndReason.siblingFirst => end.serverMessage ?? l.svcPaySiblingFirst,
    };
    if (end.reason == PaymentEndReason.paid) Haptics.medium();
    // Kardeş indiriminde kayıt kapanmadı: önce öteki kayıt ödenir, bu kayıt Başvurularım'da ödeme bekler.
    final closed = end.outcome == PaymentOutcome.failed && end.reason != PaymentEndReason.siblingFirst;
    // Açık alt sayfa varsa (3D'den çıkış sorusu) önce o kapanır.
    final route = ModalRoute.of(context);
    Navigator.of(context)
      ..popUntil((r) => r == route)
      ..pop(PaymentResult(end.outcome, message: message, closed: closed, code: end.code));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PaymentViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final page = vm.bankPage;
    return PopScope(
      // Redden sonra geri: kayıt süre dolana kadar ödeme bekler (Başvurularım'dan ödenir).
      canPop: vm.phase == PaymentPhase.form || vm.phase == PaymentPhase.address || vm.phase == PaymentPhase.rejected,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && vm.phase == PaymentPhase.bank) _leaveBank(vm);
      },
      child: Scaffold(
        backgroundColor: p.bg,
        bottomNavigationBar: vm.phase == PaymentPhase.form || vm.phase == PaymentPhase.starting
            ? _PayBar(vm: vm, onPay: () => _submit(vm))
            : null,
        body: switch (vm.phase) {
          PaymentPhase.bank when page != null => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(
                title: l.svcBankTitle,
                titleSize: 22,
                onBack: () => _leaveBank(vm),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: (widget.bankViewBuilder ?? _bankView)(
                  context,
                  page,
                  onReturned: () => _bankDone(vm.bankReturned),
                  onFailed: () => _bankDone(vm.bankFailed),
                  onReplied: vm.bankReplied,
                ),
              ),
            ],
          ),
          PaymentPhase.rejected when vm.rejection != null => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(title: l.svcCardTitle, titleSize: 28),
              Expanded(
                child: PaymentRejectedPanel(
                  rejection: vm.rejection!,
                  holdUntil: vm.holdUntil,
                  left: () => vm.holdLeft ?? Duration.zero,
                  onRetry: vm.retry,
                  onExpired: () => _holdExpired(vm),
                ),
              ),
            ],
          ),
          PaymentPhase.address => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(title: l.svcCardTitle, titleSize: 28),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    AppCard(
                      padding: const EdgeInsets.all(18),
                      child: InvoiceAddressForm(
                        stillMissing: vm.addressStillMissing,
                        checking: vm.loadingInfo,
                        onDone: () => _addressAdded(vm),
                        onCancel: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          PaymentPhase.verifying || PaymentPhase.bank => const _Verifying(),
          _ => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(title: l.svcCardTitle, titleSize: 28),
              Expanded(
                child: _CardForm(
                  vm: vm,
                  scroll: _formScroll,
                  number: _number,
                  expiry: _expiry,
                  cvv: _cvv,
                  holder: _holder,
                  onEdited: () => vm.edited(_draft),
                  onFillTestCard: widget.showTestCard ? () => _fillTestCard(vm) : null,
                  testCardIndex: _testCard,
                  onHoldExpired: () => _holdExpired(vm),
                  onReloadConsents: () => _reloadConsents(vm),
                ),
              ),
            ],
          ),
        },
      ),
    );
  }

  static Widget _bankView(
    BuildContext context,
    BankPage page, {
    required VoidCallback onReturned,
    required VoidCallback onFailed,
    required VoidCallback onReplied,
  }) => BankWebView(page: page, onReturned: onReturned, onFailed: onFailed, onReplied: onReplied);
}

class _CardForm extends StatelessWidget {
  const _CardForm({
    required this.vm,
    required this.scroll,
    required this.number,
    required this.expiry,
    required this.cvv,
    required this.holder,
    required this.onEdited,
    this.onFillTestCard,
    required this.onHoldExpired,
    required this.onReloadConsents,
    this.testCardIndex,
  });

  final PaymentViewModel vm;
  final ScrollController scroll;
  final TextEditingController number, expiry, cvv, holder;
  final VoidCallback onEdited;

  /// Formda gösterilen tutma sayacı sıfırlandı (redden sonra süre doldu).
  final VoidCallback onHoldExpired;
  final VoidCallback onReloadConsents;

  /// Yalnız test sürümünde ([TestCard.enabled]); null → test kartı kutusu çizilmez.
  final VoidCallback? onFillTestCard;

  /// Formdaki test kartının sırası ([TestCardNotice.index]).
  final int? testCardIndex;

  String? _error(BuildContext context, CardField field) {
    final l = context.l10n;
    final code = vm.errors[field];
    if (code == null) return null;
    if (code.startsWith('cvv:')) return l.svcCardErrCvv(int.tryParse(code.substring(4)) ?? 3);
    return switch (field) {
      CardField.number => l.svcCardErrNumber,
      CardField.expiry => l.svcCardErrExpiry,
      CardField.cvv => l.svcCardErrCvv(3),
      CardField.holder => l.svcCardErrHolder,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final enabled = vm.phase == PaymentPhase.form;
    final notice = switch (vm.notice) {
      PaymentNotice.bankIncomplete => l.svcCardBankIncomplete,
      PaymentNotice.bankPageFailed => l.svcCardBankPageFailed,
      PaymentNotice.consentMissing => l.svcPayConsentMissing,
      PaymentNotice.consentRenewed => l.svcPayConsentRenewed,
      PaymentNotice.consentLoadFailed => l.svcPayConsentLoadFailed,
      PaymentNotice.refundTermMissing => l.iadeMissing,
      PaymentNotice.refundTermUnsupported => l.iadeUnsupported,
      null => null,
    };
    final error = vm.error;
    final rejection = vm.rejection;
    final holdUntil = vm.holdUntil;
    return AutofillGroup(
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _AmountCard(vm: vm),
          if (vm.request.steps > 1) ApplyNotice(text: l.svcCardStepNote),
          // Bankadan dönüş notu ve ödeme hatası sonradan belirir: ekran okuyucu kendiliğinden okur (WCAG 4.1.3).
          if (notice != null)
            ApplyNotice(
              text: notice,
              tone: NoticeTone.warning,
              live: true,
              child: vm.notice != PaymentNotice.consentLoadFailed
                  ? null
                  : Padding(
                      padding: const EdgeInsetsDirectional.only(start: 24, top: 8),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AppButton(
                          label: l.commonRetry,
                          variant: AppButtonVariant.outlineInk,
                          size: AppButtonSize.medium,
                          expand: false,
                          busy: vm.consents.loading || vm.loadingInfo,
                          onPressed: onReloadConsents,
                        ),
                      ),
                    ),
            ),
          if (error != null) ApplyNotice(text: errorMessageOf(context, error), tone: NoticeTone.danger, live: true),
          // 3D'siz POS reddi (`odeme.red_*`): form açık kalır; neden ve (bu ekranda öğrenildiyse) son an + kalan süre.
          if (rejection != null)
            ApplyNotice(
              text: rejectionMessageFor(l, rejection),
              tone: NoticeTone.danger,
              live: true,
              child: holdUntil == null
                  ? null
                  : Padding(
                      padding: const EdgeInsetsDirectional.only(start: 24, top: 6),
                      child: HoldCountdown(until: holdUntil, left: () => vm.holdLeft ?? Duration.zero, onExpired: onHoldExpired, color: p.pinkT),
                    ),
            ),
          if (vm.consents.boxCount > 0)
            PaymentConsentCard(
              consents: vm.consents,
              onChanged: vm.acceptConsent,
              onRefundTerm: (v) => vm.acceptRefundTerm(value: v),
            ),
          if (onFillTestCard != null) TestCardNotice(index: testCardIndex, onFill: enabled ? onFillTestCard : null),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: l.svcCardNumber,
                  controller: number,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [CardNumberFormatter()],
                  autofillHints: const [AutofillHints.creditCardNumber],
                  textInputAction: TextInputAction.next,
                  errorText: _error(context, CardField.number),
                  onChanged: (_) => onEdited(),
                  letterSpacing: 1,
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: l.svcCardExpiry,
                        hint: l.svcCardExpiryHint,
                        controller: expiry,
                        enabled: enabled,
                        keyboardType: TextInputType.number,
                        inputFormatters: const [CardExpiryFormatter()],
                        autofillHints: const [AutofillHints.creditCardExpirationDate],
                        textInputAction: TextInputAction.next,
                        errorText: _error(context, CardField.expiry),
                        onChanged: (_) => onEdited(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        label: l.svcCardCvv,
                        controller: cvv,
                        enabled: enabled,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                        autofillHints: const [AutofillHints.creditCardSecurityCode],
                        textInputAction: TextInputAction.next,
                        errorText: _error(context, CardField.cvv),
                        onChanged: (_) => onEdited(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(l.svcCardCvvHelp, style: AppTypography.body(12, weight: FontWeight.w600, color: p.mut, height: 1.35)),
                const SizedBox(height: 14),
                AppTextField(
                  label: l.svcCardHolder,
                  controller: holder,
                  enabled: enabled,
                  keyboardType: TextInputType.name,
                  inputFormatters: [LengthLimitingTextInputFormatter(CardRules.maxHolder + 10)],
                  autofillHints: const [AutofillHints.creditCardName],
                  textInputAction: TextInputAction.done,
                  errorText: _error(context, CardField.holder),
                  onChanged: (_) => onEdited(),
                ),
                const SizedBox(height: 6),
                Text(l.svcCardHolderHelp, style: AppTypography.body(12, weight: FontWeight.w600, color: p.mut, height: 1.35)),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: AppIcon(AppIcons.lock, size: 16, color: p.mut, strokeWidth: 2.4),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l.svcCardSecurityNote, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut, height: 1.4)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const FaqSection(category: FaqCategory.payment),
        ],
      ),
    );
  }
}

/// En üstte kayıt özeti (program, kimin için, dönem, seans; özet yoksa yalnız ad), altında ödenecek tutar (sunucunun
/// hizmet bedeli) + tek çekim etiketi. Kayıtta bakiye kullanıldıysa tutarın üstünde dökümü: hizmet bedeli
/// (`hizmetBedeli + bakiyeDusumu`) ve bakiyeden düşülen (site `odeme-ozeti`).
class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.vm});

  final PaymentViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final amount = vm.amount;
    final title = vm.request.title?.trim() ?? '';
    final request = vm.request;
    final summary = request.summary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: AppCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (request.steps > 1) ...[
              Text(l.svcCardStep(request.step, request.steps), style: AppTypography.body(13, weight: FontWeight.w800, color: p.teal)),
              const SizedBox(height: 6),
            ],
            if (summary != null) ...[
              RegistrationSummaryView(summary: summary, titleSize: 17),
              const SizedBox(height: 16),
              Divider(height: 1, thickness: 1, color: p.line),
              const SizedBox(height: 14),
            ] else if (title.isNotEmpty) ...[
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.cardTitle.copyWith(color: p.ink)),
              const SizedBox(height: 10),
            ],
            if (amount != null && vm.balanceDeduction > 0) ...[
              AmountLine(label: l.svcCardServiceFee, value: SvcFmt.money(context, amount + vm.balanceDeduction)),
              const SizedBox(height: 4),
              AmountLine(
                label: l.svcBalanceLine,
                value: l.svcMinus(SvcFmt.money(context, vm.balanceDeduction)),
                valueColor: p.grnT,
              ),
              const SizedBox(height: 10),
            ],
            Text(l.svcCardAmount, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
            const SizedBox(height: 4),
            // Dar ekranda ve büyük yazıda yan yana sığmazsa etiket alt satıra iner.
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (vm.loadingAmount)
                    const Shimmer(child: SkeletonBox(width: 120, height: 30, radius: 10))
                  else
                    Text(amount == null ? '—' : SvcFmt.money(context, amount), style: AppTypography.display(30, color: p.ink)),
                  Container(
                    constraints: const BoxConstraints(minHeight: 26),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(13), border: Border.all(color: p.line)),
                    child: Text(l.svcCardSingle, style: AppTypography.body(12, weight: FontWeight.w800, color: p.ink)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PayBar extends StatelessWidget {
  const _PayBar({required this.vm, required this.onPay});

  final PaymentViewModel vm;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final amount = vm.amount;
    // Kısa ekranda ve büyük yazıda çubuk formu örtmesin: güven satırı ve kart logoları çizilmez (güvenlik notu formda da var).
    final compact = MediaQuery.sizeOf(context).height / MediaQuery.textScalerOf(context).scale(1) < 420;
    return StickyBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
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
            const SizedBox(height: 8),
          ],
          // "Öde" neden kapalı: işaretlenmemiş kutu var.
          if (vm.consents.boxCount > 0 && !vm.consents.complete) ...[
            Text(
              vm.consents.refundTerm == null
                  ? l.svcPayConsentHint
                  : vm.consents.boxCount == 1
                  ? l.iadeTickOne
                  : l.iadeTickAll(vm.consents.boxCount),
              textAlign: TextAlign.center,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink, height: 1.35),
            ),
            const SizedBox(height: 8),
          ],
          AppButton(
            label: amount == null ? l.svcCardPayPlain : l.svcCardPay(SvcFmt.money(context, amount)),
            busy: vm.phase == PaymentPhase.starting,
            onPressed: vm.canPay ? onPay : null,
          ),
        ],
      ),
    );
  }
}

/// Sonuç sunucuya sorulurken (en çok ~15 sn).
class _Verifying extends StatelessWidget {
  const _Verifying();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 4, color: p.teal)),
                const SizedBox(height: 20),
                Text(l.svcCardVerifying, textAlign: TextAlign.center, style: AppTypography.display(22, color: p.ink)),
                const SizedBox(height: 8),
                Text(l.svcCardVerifyingSub, textAlign: TextAlign.center, style: AppTypography.body(15, color: p.mut, height: 1.4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

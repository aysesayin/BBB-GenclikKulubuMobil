import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../view_model/cart_data.dart';

/// Sepet · "Kupon kodu" satırı (kupon bakiyesi satırıyla aynı kart). Kod yoksa "Ekle" → kod sayfası; uygulanmışsa
/// kod, önizlenen indirim, kuponun artan kısmının nereye gideceği ve "Kaldır". İndirim onaylamada kesinleşir (sunucu
/// kuponu tam fiyata, tek kaleme uygular).
class CouponCodeRow extends StatelessWidget {
  const CouponCodeRow({
    super.key,
    required this.code,
    required this.amount,
    this.leftover = 0,
    this.leftoverToBalance = false,
    required this.onAdd,
    required this.onRemove,
  });

  final String? code;
  final num amount;

  /// Tutar kuponunun kullanılmayan kısmı (0 = yok); [leftoverToBalance]: kurumdaki bakiyeye eklenir, değilse kuponda kalır.
  final num leftover;
  final bool leftoverToBalance;
  final VoidCallback onAdd, onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final applied = code;
    return MergeSemantics(
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            AppIcon(SvcIcons.ticket, size: 22, color: p.teal),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UnbrokenText(l.svcCouponCodeTitle, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                  Text(
                    applied == null ? l.svcCouponCodeSub : l.svcCouponCodeApplied(applied, SvcFmt.price(context, amount)),
                    style: AppTypography.body(12, color: applied == null ? p.mut : p.grnT),
                  ),
                  if (applied != null && leftover > 0)
                    Text(
                      leftoverToBalance
                          ? l.kuponLeftoverToBalance(SvcFmt.price(context, leftover))
                          : l.kuponLeftoverStays(SvcFmt.price(context, leftover)),
                      style: AppTypography.body(12, color: p.mut, height: 1.35),
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: applied == null ? onAdd : onRemove,
              child: Text(applied == null ? l.svcCouponCodeAdd : l.svcCouponCodeRemove),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kupon kodu sayfası: kod yazılır, [onApply] önizler. Geçerliyse sayfa kapanır (true); değilse sunucunun sebebi ya
/// da genel uyarı alanın altında görünür.
abstract final class CouponCodeSheet {
  static Future<bool?> show(BuildContext context, {required Future<CouponProblem?> Function(String code) onApply}) =>
      AppSheet.show<bool>(context, builder: (_) => _CouponCodeBody(onApply: onApply));
}

/// Kupon sayfasındaki uyarı: geçersiz kuponda sunucunun sebebi (yoksa kupon uyarısı); başka hata (çocuk profili 403,
/// ağ, bakım …) ortak hata metniyle ([errorMessageFor]) — "kupon geçersiz" denmez.
String couponProblemText(AppLocalizations l, CouponProblem p) => switch (p) {
  CouponProblem(:final error?) => errorMessageFor(l, error),
  CouponProblem(:final message?) when message.trim().isNotEmpty => message,
  _ => l.svcCouponCodeInvalid,
};

class _CouponCodeBody extends StatefulWidget {
  const _CouponCodeBody({required this.onApply});

  final Future<CouponProblem?> Function(String code) onApply;

  @override
  State<_CouponCodeBody> createState() => _CouponCodeBodyState();
}

class _CouponCodeBodyState extends State<_CouponCodeBody> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_busy) return;
    final l = context.l10n;
    // Boş kodda düğme sessizce hiçbir şey yapmaz değil: alanın altında ne yapılacağı yazar (WCAG 3.3.1).
    if (_code.text.trim().isEmpty) {
      setState(() => _error = l.a11yServicesCouponEmpty);
      return;
    }
    setState(() => _busy = true);
    final problem = await widget.onApply(_code.text);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = couponProblemText(l, problem);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(header: true, child: Text(l.svcCouponCodeTitle, style: AppTypography.display(22, color: p.ink))),
        const SizedBox(height: 6),
        Text(l.svcCouponCodeNote, style: AppTypography.body(13, color: p.mut)),
        const SizedBox(height: 16),
        AppTextField(
          label: l.svcCouponCodeTitle,
          hint: l.svcCouponCodeHint,
          controller: _code,
          errorText: _error,
          textInputAction: TextInputAction.done,
          inputFormatters: [_UpperCase()],
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _apply(),
        ),
        const SizedBox(height: 16),
        AppButton(label: l.svcCouponCodeApply, busy: _busy, onPressed: _apply),
      ],
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_result.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/a11y.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/opportunities/counter_use.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../l10n/l10n.dart';

/// Kasada okutma sonucu: onay rozeti, "{fırsat} kullanıldı!", indirim, varsa "+N BU'AN" ve yazım notu.
/// QR ekranının alt sayfasında ve kısa kod akışında aynı içerik.
class CounterUseContent extends StatelessWidget {
  const CounterUseContent({super.key, required this.use, required this.onDone});

  final CounterUse use;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final reward = use.buanReward;
    final subtitle = [use.partnerName, use.discountLabel].where((s) => s.isNotEmpty).join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 6),
        Transform.rotate(
          angle: -6 * 3.14159 / 180,
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: p.secondary,
              borderRadius: BorderRadius.circular(AppRadii.xl),
              border: Border.all(color: p.onTile, width: 3),
              boxShadow: [BoxShadow(color: p.onTile, offset: const Offset(4, 4))],
            ),
            alignment: Alignment.center,
            child: AppIcon(AppIcons.check, size: 44, color: p.onTile, strokeWidth: 3),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            l.oppCounterUsedTitle(use.title),
            textAlign: TextAlign.center,
            style: AppTypography.display(24, color: p.ink),
          ),
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.body(15, weight: FontWeight.w800, color: p.mut),
          ),
        ],
        if (reward != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            label: l.buanAmount(Fmt.signed(reward)),
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BuanCoin(size: 40),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l.buanAmount(Fmt.signed(reward)), maxLines: 1, style: AppTypography.number(40, color: p.purT)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l.oppCounterRewardNote,
            textAlign: TextAlign.center,
            style: AppTypography.body(14, color: p.mut),
          ),
        ],
        if (use.repeat) ...[
          const SizedBox(height: 8),
          Text(
            l.oppCounterRepeat,
            textAlign: TextAlign.center,
            style: AppTypography.body(14, color: p.mut),
          ),
        ],
        const SizedBox(height: 16),
        AppButton(label: l.cardScanDone, onPressed: onDone),
      ],
    );
  }
}

/// Kamerası çalışmayan kullanıcı yetkilinin ekranındaki 6 haneli kodu girer (`POST firsatlar/okut {k}`).
/// Başarıda aynı alt sayfa sonucu gösterir.
abstract final class ShortCodeSheet {
  static Future<void> show(BuildContext context) async {
    final use = await AppSheet.show<CounterUse>(context, builder: (_) => const _ShortCodeForm());
    if (use == null || !context.mounted) return;
    await AppSheet.show<void>(
      context,
      builder: (ctx) => _AnnounceOnShow(
        message: ctx.l10n.oppCounterUsedTitle(use.title),
        child: CounterUseContent(use: use, onDone: () => Navigator.of(ctx).pop()),
      ),
    );
  }
}

/// Alt sayfa açılınca sonucu bir kez ekran okuyucuya söyler: BU'AN kazanılmasa da "… kullanıldı!" duyulur (WCAG 4.1.3).
/// QR ekranında aynı içerik sonuç sayfasının adıyla (ScanSheetFrame) söylendiğinden orada kullanılmaz.
class _AnnounceOnShow extends StatefulWidget {
  const _AnnounceOnShow({required this.message, required this.child});

  final String message;
  final Widget child;

  @override
  State<_AnnounceOnShow> createState() => _AnnounceOnShowState();
}

class _AnnounceOnShowState extends State<_AnnounceOnShow> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.announce(widget.message);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ShortCodeForm extends StatefulWidget {
  const _ShortCodeForm();

  @override
  State<_ShortCodeForm> createState() => _ShortCodeFormState();
}

class _ShortCodeFormState extends State<_ShortCodeForm> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l = context.l10n;
    final code = CounterCode.tryShort(_code.text);
    if (code == null) {
      setState(() => _error = l.oppShortCodeInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await sl<OpportunityRepository>().redeemAtCounter(code);
    if (!mounted) return;
    switch (r) {
      case Success(:final data):
        Navigator.of(context).pop(data);
      case Failure(:final error):
        setState(() {
          _busy = false;
          _error = errorMessageOf(context, error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.oppShortCodeTitle, style: AppTypography.display(22, color: p.ink)),
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: l.oppShortCodeHint,
          controller: _code,
          errorText: _error,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          letterSpacing: 6,
        ),
        const SizedBox(height: 16),
        AppButton(label: l.oppShortCodeSend, busy: _busy, onPressed: _busy ? null : _submit),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/firm/firm.dart';
import '../../../l10n/l10n.dart';
import '../view_model/firm_legacy_code_view_model.dart';

/// "Eski kodu doğrula": okutmadan önce alınmış kasada kodları süreleri dolana kadar burada doğrulanır ve
/// "kullanıldı" işaretlenir. Yedek kodda fırsat seçilir.
class FirmLegacyCodeCard extends StatefulWidget {
  const FirmLegacyCodeCard({super.key, required this.offers});

  final List<FirmOffer> offers;

  @override
  State<FirmLegacyCodeCard> createState() => _FirmLegacyCodeCardState();
}

class _FirmLegacyCodeCardState extends State<FirmLegacyCodeCard> {
  final _code = TextEditingController();
  String? _offerId;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _message(AppException e) => switch (e.code) {
    'firsat.firsat_secilmeli' => context.l10n.frmLegacyOfferRequired,
    _ => errorMessageOf(context, e),
  };

  Future<void> _pickOffer() async {
    final l = context.l10n;
    final id = await AppSheet.show<String>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.frmLegacyOffer, style: AppTypography.display(22, color: ctx.palette.ink))),
          const SizedBox(height: 8),
          for (final o in widget.offers)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              title: Text(o.title, style: AppTypography.body(15, weight: FontWeight.w800, color: ctx.palette.ink)),
              selected: o.id == _offerId,
              onTap: () => Navigator.of(ctx).pop(o.id),
            ),
        ],
      ),
    );
    if (id != null && mounted) setState(() => _offerId = id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<FirmLegacyCodeViewModel>();
    final offer = widget.offers.where((o) => o.id == _offerId).firstOrNull;
    final result = vm.result;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.frmLegacyIntro, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut)),
          const SizedBox(height: 12),
          AppTextField(
            label: l.frmLegacyCode,
            controller: _code,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(FirmLegacyCodeViewModel.maxLength)],
            onChanged: (_) => vm.clear(),
            onSubmitted: (v) => vm.verify(v, offerId: _offerId),
          ),
          if (widget.offers.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Etiket düğmenin adında: "Fırsat (yedek kodda): Seç" (WCAG 1.3.1 / 2.5.3); ayrıca ikinci kez okunmaz.
            ExcludeSemantics(child: Text(l.frmLegacyOffer, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink))),
            const SizedBox(height: 6),
            AppButton.outline(
              label: offer?.title ?? l.frmLegacyOfferPick,
              semanticLabel: l.a11yProfileLabelValue(l.frmLegacyOffer, offer?.title ?? l.frmLegacyOfferPick),
              trailingIcon: AppIcons.chevronDown,
              onPressed: vm.busy ? null : _pickOffer,
            ),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: l.frmLegacyVerify,
            size: AppButtonSize.medium,
            busy: vm.busy && result == null,
            onPressed: vm.busy ? null : () => vm.verify(_code.text, offerId: _offerId),
          ),
          if (vm.error case final e?)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_message(e), style: AppTypography.body(13, weight: FontWeight.w700, color: p.errorText)),
              ),
            ),
          if (result != null) _Result(result: result, busy: vm.busy, onUse: vm.markUsed),
        ],
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.result, required this.busy, required this.onUse});

  final FirmCodeCheck result;
  final bool busy;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final r = result;
    final ok = r.usable;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ok ? p.successSoft : p.sf2,
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(r.message, style: AppTypography.body(15, weight: FontWeight.w900, color: ok ? p.successText : p.ink)),
            if (r.offerTitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [r.offerTitle, if (r.discountLabel.isNotEmpty) r.discountLabel].join(' · '),
                style: AppTypography.body(13, weight: FontWeight.w700, color: p.ink),
              ),
            ],
            if (r.personName case final name?) ...[
              const SizedBox(height: 2),
              Text(l.frmLegacyOwner(name), style: AppTypography.body(13, color: p.mut)),
            ],
            if (ok) ...[
              const SizedBox(height: 12),
              AppButton(label: l.frmLegacyUse, size: AppButtonSize.medium, busy: busy, onPressed: busy ? null : onUse),
            ],
          ],
        ),
      ),
    );
  }
}

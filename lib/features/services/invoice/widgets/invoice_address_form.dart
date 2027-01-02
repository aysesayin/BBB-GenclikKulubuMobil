import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/invoice.dart';
import '../../../../data/repositories/invoice_repository.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/hesap_reconnect.dart';
import '../../../profile/widgets/profile_ui.dart';
import '../invoice_texts.dart';
import '../view_model/invoice_address_view_model.dart';
import 'invoice_select_field.dart';

/// Fatura adresi: il, ilçe, açık adres (site `FaturaAdresiFormu`). Bir kez sorulur, Bursa Hesabı'na yazılır. Adres
/// yalnız bu formun alanlarında durur ve çıkarken silinir; saklanmaz.
class InvoiceAddressForm extends StatelessWidget {
  const InvoiceAddressForm({
    super.key,
    required this.onDone,
    required this.onCancel,
    this.stillMissing = false,
    this.checking = false,
    @visibleForTesting this.createViewModel,
  });

  /// Kaydedildi ya da kişi adresini başka yerden eklediğini söyledi.
  final VoidCallback onDone;
  final VoidCallback onCancel;

  /// Kaydedildikten sonra da eksik göründü.
  final bool stillMissing;

  /// Çağıran, adresin görünüp görünmediğini soruyor.
  final bool checking;
  final InvoiceAddressViewModel Function()? createViewModel;

  static InvoiceAddressViewModel _create() => InvoiceAddressViewModel(
    sl<InvoiceRepository>(),
    operations: () => sl<ProfileRepository>().accountOperations(),
    reconnect: reconnectBursaHesap,
  );

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => (createViewModel ?? _create)()..load(),
    child: _Body(onDone: onDone, onCancel: onCancel, stillMissing: stillMissing, checking: checking),
  );
}

class _Body extends StatefulWidget {
  const _Body({required this.onDone, required this.onCancel, required this.stillMissing, required this.checking});

  final VoidCallback onDone, onCancel;
  final bool stillMissing, checking;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  static const _defaultCity = 'Bursa';

  final _district = TextEditingController();
  final _address = TextEditingController();
  String _city = _defaultCity;

  @override
  void dispose() {
    for (final c in [_district, _address]) {
      c
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  void _pickCity(InvoiceAddressViewModel vm, String city) {
    if (city == _city) return;
    setState(() {
      _city = city;
      _district.clear();
    });
    vm
      ..edited(InvoiceAddressField.city)
      ..edited(InvoiceAddressField.district);
  }

  Future<void> _save(InvoiceAddressViewModel vm) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final saved = await vm.save(InvoiceAddress(city: _city, district: _district.text, address: _address.text));
    if (saved && mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InvoiceAddressViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final options = vm.options;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.fatAdrTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 8),
        Text(l.fatAdrIntro, style: AppTypography.body(15, color: p.mut, height: 1.4)),
        if (widget.stillMissing && !widget.checking) ...[const SizedBox(height: 12), InlineAlert(l.fatAdrStillMissing)],
        const SizedBox(height: 16),
        if (vm.block case final block?)
          ..._blocked(vm, block)
        else if (vm.loadError case final e?) ...[
          InlineAlert(invoiceErrorFor(l, e)),
          const SizedBox(height: 16),
          AppButton(label: l.commonRetry, onPressed: vm.load),
          const SizedBox(height: 8),
          AppButton.text(label: l.fatAdrCancel, onPressed: widget.onCancel),
        ] else if (options == null)
          const Shimmer(
            child: Column(
              children: [SkeletonBox(height: 52, radius: 16), SizedBox(height: 14), SkeletonBox(height: 52, radius: 16), SizedBox(height: 14), SkeletonBox(height: 96, radius: 16)],
            ),
          )
        else
          ..._form(vm, options),
      ],
    );
  }

  List<Widget> _blocked(InvoiceAddressViewModel vm, InvoiceAddressBlock block) {
    final l = context.l10n;
    final reconnect = block == InvoiceAddressBlock.reconnect;
    return [
      InlineAlert(reconnect ? l.fatAdrErrReconnect : l.fatAdrErrClosed),
      if (vm.error case final e?) ...[const SizedBox(height: 12), InlineAlert(errorMessageOf(context, e))],
      const SizedBox(height: 16),
      if (reconnect) ...[
        AppButton(label: l.hsqQualReconnectAction, busy: vm.busy, onPressed: widget.checking ? null : vm.reconnect),
        const SizedBox(height: 8),
      ],
      AppButton.outline(label: l.fatAdrCheck, busy: widget.checking, onPressed: vm.busy ? null : widget.onDone),
      const SizedBox(height: 8),
      AppButton.text(label: l.fatAdrCancel, onPressed: vm.busy ? null : widget.onCancel),
    ];
  }

  List<Widget> _form(InvoiceAddressViewModel vm, InvoiceAddressOptions options) {
    final l = context.l10n;
    final busy = vm.busy || widget.checking;
    final districts = options.districts[_city];
    final districtError = vm.invalid.contains(InvoiceAddressField.district) ? l.fatAdrErrDistrict : null;
    return [
      const RequiredLegend(),
      const SizedBox(height: 12),
      InvoiceSelectField(
        key: const Key('invoiceAddressCity'),
        label: l.fatAdrCity,
        hint: l.fatAdrCityPick,
        options: options.cities,
        value: options.cities.contains(_city) ? _city : null,
        errorText: vm.invalid.contains(InvoiceAddressField.city) ? l.fatAdrErrCity : null,
        onChanged: busy ? null : (v) => _pickCity(vm, v),
      ),
      const SizedBox(height: 14),
      if (districts != null)
        InvoiceSelectField(
          key: ValueKey('invoiceAddressDistrict-$_city'),
          label: l.fatAdrDistrict,
          hint: l.fatAdrDistrictPick,
          options: districts,
          value: districts.contains(_district.text) ? _district.text : null,
          errorText: districtError,
          onChanged: busy
              ? null
              : (v) {
                  setState(() => _district.text = v);
                  vm.edited(InvoiceAddressField.district);
                },
        )
      else
        AppTextField(
          label: '${l.fatAdrDistrict} *',
          controller: _district,
          enabled: !busy,
          inputFormatters: [LengthLimitingTextInputFormatter(64)],
          autofillHints: const [AutofillHints.addressCity],
          textInputAction: TextInputAction.next,
          errorText: districtError,
          onChanged: (_) => vm.edited(InvoiceAddressField.district),
        ),
      const SizedBox(height: 14),
      AppTextField(
        label: '${l.fatAdrAddress} *',
        helper: l.fatAdrAddressHint,
        controller: _address,
        enabled: !busy,
        maxLines: 3,
        keyboardType: TextInputType.streetAddress,
        inputFormatters: [LengthLimitingTextInputFormatter(options.maxLength)],
        autofillHints: const [AutofillHints.fullStreetAddress],
        errorText: vm.invalid.contains(InvoiceAddressField.address) ? l.fatAdrErrAddress(options.minLength, options.maxLength) : null,
        onChanged: (_) => vm.edited(InvoiceAddressField.address),
      ),
      if (vm.error case final e?) ...[const SizedBox(height: 12), InlineAlert(invoiceErrorFor(l, e))],
      const SizedBox(height: 20),
      AppButton(label: l.fatAdrSave, busy: busy, onPressed: busy ? null : () => _save(vm)),
      const SizedBox(height: 8),
      AppButton.text(label: l.fatAdrCancel, onPressed: busy ? null : widget.onCancel),
    ];
  }
}

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';

/// Kargo teslimli hediye için adres. Değerler yalnız bellekte; talep gidince bırakılır (KVKK).
abstract final class GiftAddressSheet {
  static Future<GiftAddress?> show(BuildContext context, {GiftAddress? initial}) =>
      AppSheet.show<GiftAddress>(context, builder: (_) => _Body(initial: initial));
}

class _Body extends StatefulWidget {
  const _Body({this.initial});

  final GiftAddress? initial;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final _name = TextEditingController(text: widget.initial?.fullName);
  late final _phone = TextEditingController(text: widget.initial?.phone);
  late final _line = TextEditingController(text: widget.initial?.address);
  late final _city = TextEditingController(text: widget.initial?.city);
  late final _district = TextEditingController(text: widget.initial?.district);
  late final _postal = TextEditingController(text: widget.initial?.postalCode);

  GiftAddress get _value => GiftAddress(
    fullName: _name.text.trim(),
    phone: _phone.text.trim(),
    address: _line.text.trim(),
    city: _city.text.trim(),
    district: _district.text.trim(),
    postalCode: _postal.text.trim(),
  );

  @override
  void dispose() {
    for (final c in [_name, _phone, _line, _city, _district, _postal]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    void changed(String _) => setState(() {});
    // Otomatik doldurma ipuçları: telefon kayıtlı adresi önerebilir (WCAG 1.3.5).
    Widget field(String label, TextEditingController c, String hint, {TextInputType? type, int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppTextField(
        label: label,
        controller: c,
        keyboardType: type,
        maxLines: lines,
        onChanged: changed,
        autofillHints: [hint],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.buanGiftAddressTitle, style: AppTypography.display(24, color: p.ink)),
        ),
        const SizedBox(height: 6),
        Text(l.buanGiftAddressNote, style: AppTypography.body(13, color: p.mut)),
        const SizedBox(height: 14),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field(l.buanGiftAddressName, _name, AutofillHints.name),
              field(l.buanGiftAddressPhone, _phone, AutofillHints.telephoneNumber, type: TextInputType.phone),
              field(l.buanGiftAddressLine, _line, AutofillHints.fullStreetAddress, lines: 3),
              // Türkiye adres düzeninde il bölge (state), ilçe yerleşim yeri (city) karşılığıdır.
              field(l.buanGiftAddressCity, _city, AutofillHints.addressState),
              field(l.buanGiftAddressDistrict, _district, AutofillHints.addressCity),
              field(l.buanGiftAddressPostal, _postal, AutofillHints.postalCode, type: TextInputType.number),
            ],
          ),
        ),
        const SizedBox(height: 6),
        AppButton.buan(label: l.buanGiftAddressContinue, onPressed: _value.isComplete ? () => Navigator.of(context).pop(_value) : null),
      ],
    );
  }
}

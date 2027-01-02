import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/secure_screen.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/invoice.dart';
import '../../../../data/repositories/invoice_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/profile_ui.dart';
import '../invoice_pdf.dart';
import '../invoice_texts.dart';
import 'invoice_address_form.dart';

typedef InvoiceShare = Future<void> Function(Uint8List bytes, {required String name, Rect? origin});

/// Ödemenin faturası (site `FaturaSatiri`): kesildiyse PDF düğmesi ve belge numarası, adres eksikse "Adresimi ekle",
/// değilse "hazırlanıyor".
class InvoiceRow extends StatefulWidget {
  const InvoiceRow({
    super.key,
    required this.invoice,
    required this.name,
    required this.onStale,
    @visibleForTesting this.share = shareInvoicePdf,
    @visibleForTesting this.openAddressForm,
  });

  final Invoice invoice;

  /// Ödemenin konusu (program ya da sporcu adı); düğmenin erişilebilir adında.
  final String name;

  /// Fatura artık yok (404): liste yenilensin.
  final VoidCallback onStale;
  final InvoiceShare share;

  /// Testte adres formunun yerine geçer; adres eklendiyse true döner.
  final Future<bool> Function(BuildContext context)? openAddressForm;

  @override
  State<InvoiceRow> createState() => _InvoiceRowState();
}

class _InvoiceRowState extends State<InvoiceRow> {
  bool _downloading = false;
  bool _addressAdded = false;
  String? _error;

  Future<void> _download() async {
    if (_downloading) return;
    final l = context.l10n;
    // iPad'de paylaşım penceresi düğmenin yanında açılır.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() {
      _downloading = true;
      _error = null;
    });
    String? error;
    var stale = false;
    try {
      switch (await sl<InvoiceRepository>().pdf(widget.invoice.id)) {
        case Success(:final data):
          await widget.share(data, name: widget.invoice.documentNo ?? '', origin: origin);
        case Failure(error: NotFoundException()):
          error = l.fatNotFound;
          stale = true;
        case Failure(error: NetworkException()):
          error = l.fatDownloadFailed;
        case Failure(error: final e):
          error = invoiceErrorFor(l, e);
      }
    } on Object {
      error = l.fatDownloadFailed; // dosya yazılamadı ya da paylaşım penceresi açılamadı
    }
    if (!mounted) return;
    setState(() {
      _downloading = false;
      _error = error;
    });
    if (stale) widget.onStale();
  }

  Future<void> _addAddress() async {
    final added = await (widget.openAddressForm ?? _showForm)(context);
    if (added && mounted) setState(() => _addressAdded = true);
  }

  static Future<bool> _showForm(BuildContext context) async {
    await SecureScreen.set(on: true);
    try {
      if (!context.mounted) return false;
      return await AppSheet.show<bool>(
            context,
            builder: (ctx) => InvoiceAddressForm(
              onDone: () => Navigator.of(ctx).pop(true),
              onCancel: () => Navigator.of(ctx).pop(false),
            ),
          ) ??
          false;
    } finally {
      await SecureScreen.set(on: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final invoice = widget.invoice;
    Widget status(String text, {Color? color}) =>
        Text(text, style: AppTypography.body(13, weight: FontWeight.w800, color: color ?? p.mut, height: 1.35));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        switch (invoice.status) {
          InvoiceStatus.issued => Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                label: l.fatDownload,
                semanticLabel: l.fatDownloadA11y(widget.name),
                variant: AppButtonVariant.outlineInk,
                size: AppButtonSize.medium,
                expand: false,
                busy: _downloading,
                onPressed: invoice.hasPdf ? _download : null,
              ),
              if (invoice.documentNo case final no?) Directionality(textDirection: TextDirection.ltr, child: status(no)),
            ],
          ),
          InvoiceStatus.addressNeeded when !_addressAdded => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              status(l.fatAddressNeeded, color: p.warningText),
              const SizedBox(height: 8),
              AppButton(
                label: l.fatAddressAdd,
                variant: AppButtonVariant.outlineInk,
                size: AppButtonSize.medium,
                expand: false,
                onPressed: _addAddress,
              ),
            ],
          ),
          _ => Semantics(liveRegion: _addressAdded, child: status(_addressAdded ? l.fatAddressAdded : l.fatPreparing)),
        },
        if (_error case final e?) ...[const SizedBox(height: 8), InlineAlert(e)],
      ],
    );
  }
}

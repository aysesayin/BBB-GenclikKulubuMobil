import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/payment.dart' show RefundCredit;
import '../../../../data/models/services/program_extras.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/view_model/picked_document.dart';
import '../../../profile/widgets/document_picker.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import 'cancel_no_refund_block.dart';

/// İptal talebi penceresinin sonucu: açıklama ve isteğe bağlı belge.
class CancelRequestInput {
  const CancelRequestInput({this.note = '', this.document});

  final String note;
  final PickedDocument? document;
}

/// Ödemeli kaydın iptal talebi (proje kararı 0014; site `KayitIptalOnayi` talep kipi): talebin kurumun onayına gittiği,
/// onaya kadar kaydın geçerli olduğu, iadenin yolu (karta; kurum para iadesi yapmıyorsa [CancelNoRefundBlock]), süre geçtiyse uyarı; isteğe bağlı
/// açıklama ve tek belge. Ön izleme alınamadıysa ([preview] null) yalnız genel bilgiler gösterilir.
/// [CancelRequestInput] → gönder, null → vazgeç.
class CancelRequestSheet extends StatefulWidget {
  const CancelRequestSheet({super.key, required this.preview, required this.fallbackTitle});

  final CancelPreview? preview;
  final String fallbackTitle;

  @override
  State<CancelRequestSheet> createState() => _CancelRequestSheetState();
}

class _CancelRequestSheetState extends State<CancelRequestSheet> {
  final _note = TextEditingController();
  PickedDocument? _document;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final doc = await pickDocument(context);
    if (doc == null || !mounted) return;
    setState(() => _document = doc);
    // Dosya çok büyükse uyarı alanın altında belirir; odak düğmede kaldığı için ayrıca söylenir (WCAG 4.1.3).
    if (doc.tooLarge) context.announce(context.l10n.kyiReqDocumentTooLarge);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final c = widget.preview;
    final title = (c?.programTitle.isNotEmpty ?? false) ? c!.programTitle : widget.fallbackTitle;
    // Para iadesi yapmayan kurum: karşılığı bakiye ya da kupon (kurum adı gelmese de "karta iade" yazılmaz).
    final credit = RefundCredit.parse(c?.refundMethod);
    final lines = <String>[
      l.kyiReqGoesToApproval,
      if (credit == null) ...[l.kyiReqStaysValid, l.kyiReqRefundCard],
      if ((c?.couponRestored ?? 0) > 0) l.kyiReqCoupon(SvcFmt.price(context, c!.couponRestored)),
      if ((c?.balanceRestored ?? 0) > 0) l.kyiReqBalance(SvcFmt.price(context, c!.balanceRestored)),
      if ((c?.closesTogether ?? 0) > 0) l.kyiReqEscort,
    ];
    final doc = _document;
    final tooLarge = doc?.tooLarge ?? false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.kyiReqTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 10),
        Text(l.kyiReqBody(title), style: AppTypography.body(15, color: p.mut, height: 1.4)),
        if (c?.deadlinePassed ?? false) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(14)),
            child: Text(l.kyiReqDeadlinePassed, style: AppTypography.body(13, weight: FontWeight.w800, color: p.warningText)),
          ),
        ],
        if (credit != null) ...[
          const SizedBox(height: 14),
          CancelNoRefundBlock(credit: credit, paid: c?.paid ?? 0),
        ] else if ((c?.paid ?? 0) > 0) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(l.kytCancelPaid, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink))),
              Text(SvcFmt.price(context, c!.paid), style: AppTypography.number(16, color: p.ink)),
            ],
          ),
        ],
        const SizedBox(height: 12),
        for (final line in lines) _Bullet(text: line),
        const SizedBox(height: 8),
        AppTextField(label: l.kyiReqNote, controller: _note, maxLines: 3),
        const SizedBox(height: 12),
        if (doc == null)
          AppButton.outline(label: l.kyiReqDocument, icon: AppIcons.plus, onPressed: _pick)
        else
          Row(
            children: [
              // Hata yalnız renkle değil, ikonla da: büyük dosyada onay yerine uyarı işareti (WCAG 1.4.1).
              AppIcon(tooLarge ? SvcIcons.alert : AppIcons.check, size: 16, color: tooLarge ? p.pinkT : p.grnT),
              const SizedBox(width: 8),
              Expanded(
                child: Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink)),
              ),
              AppButton.text(label: l.kyiReqDocumentRemove, expand: false, onPressed: () => setState(() => _document = null)),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            tooLarge ? l.kyiReqDocumentTooLarge : l.kyiReqDocumentHint,
            style: AppTypography.body(12, weight: tooLarge ? FontWeight.w800 : FontWeight.w500, color: tooLarge ? p.pinkT : p.mut),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          label: l.kyiReqSend,
          onPressed: tooLarge ? null : () => Navigator.of(context).pop(CancelRequestInput(note: _note.text.trim(), document: doc)),
        ),
        const SizedBox(height: 8),
        AppButton.text(label: l.kyiReqKeep, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(AppIcons.check, size: 16, color: p.mut)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: AppTypography.body(14, weight: FontWeight.w500, color: p.ink, height: 1.35))),
        ],
      ),
    );
  }
}

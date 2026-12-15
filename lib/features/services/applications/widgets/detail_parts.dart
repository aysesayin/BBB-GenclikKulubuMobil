import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../l10n/l10n.dart';

// Başvuru ayrıntısı ekranının yapı taşları: bölüm, satır, bildirim ve tarih/durum metinleri.

/// İşlem sonucu. Başarılı istek detayı yeniden yükler (ViewLoading) ve isteği başlatan satır ağaçtan düşebilir: messenger
/// ve metinler await'ten önce alınır, bildirim satırın bağlamına bakmadan gösterilir.
void showDetailToast(ScaffoldMessengerState messenger, String text) {
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String detailDate(BuildContext context, DateTime? d) => d == null ? '' : Fmt.fullDate(d.toLocal(), Localizations.localeOf(context).languageCode);

/// Ayrıntı bölümü: başlık + kart.
class DetailSection extends StatelessWidget {
  const DetailSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink))),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card), boxShadow: p.cardShadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    );
  }
}

/// Bölüm içinde soluk bilgi satırı.
class DetailMuted extends StatelessWidget {
  const DetailMuted(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(text, style: AppTypography.body(13, color: context.palette.mut)),
  );
}

/// Bölüm satırı: başlık, alt satır, durum ve isteğe bağlı eylem düğmesi.
class DetailLine extends StatelessWidget {
  const DetailLine({super.key, required this.title, this.subtitle = '', this.trailing, this.action});

  final String title, subtitle;
  final String? trailing;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink)),
                  if (subtitle.isNotEmpty) Text(subtitle, style: AppTypography.body(12, color: p.mut)),
                  if (trailing != null) Text(trailing!, style: AppTypography.body(12, weight: FontWeight.w800, color: p.accentText)),
                ],
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Telafi ve iade talebi durumunun metni.
String requestStatusText(BuildContext context, RequestStatus s) {
  final l = context.l10n;
  return switch (s) {
    RequestStatus.requested => l.svcReqRequested,
    RequestStatus.pending => l.svcReqPending,
    RequestStatus.approved => l.svcReqApproved,
    RequestStatus.rejected => l.svcReqRejected,
    RequestStatus.planned => l.svcReqPlanned,
    RequestStatus.completed => l.svcReqCompleted,
    RequestStatus.failed => l.svcReqFailed,
    RequestStatus.sending => l.svcReqSending,
    RequestStatus.cancelled => l.svcReqCancelled,
    RequestStatus.unknown => l.svcReqUnknown,
  };
}

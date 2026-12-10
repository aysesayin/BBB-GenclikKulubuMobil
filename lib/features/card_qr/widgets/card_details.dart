import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/card/digital_card.dart';
import '../../../l10n/l10n.dart';

/// Kartım › "Kart bilgileri": kartın ayrıntıları alt alta. Değeri olmayan satır çizilmez (canlıda üye no / seviye yok).
/// Kullanıcı kimliği satırı dokununca kopyalanır ([onCopyId]).
class CardDetails extends StatelessWidget {
  const CardDetails({super.key, required this.card, this.onCopyId});

  final DigitalCard card;
  final VoidCallback? onCopyId;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final rows = <Widget>[
      if (card.userId.isNotEmpty) _Row(label: l.cardDetailUserId, value: card.userId, mono: true, onCopy: onCopyId),
      _Row(label: l.cardDetailName, value: card.fullName),
      if (card.memberNo.isNotEmpty) _Row(label: l.cardDetailMemberNo, value: card.memberNo, mono: true),
      if (card.level > 0) _Row(label: l.cardDetailLevel, value: l.cardLevelBadge(card.level, card.levelName)),
      if (card.maskedTckn case final t? when t.isNotEmpty) _Row(label: l.cardDetailTckn, value: t, mono: true),
      if (card.birthDate case final d?) _Row(label: l.cardDetailBirth, value: Fmt.fullDate(d, locale)),
      if (card.memberSince case final d?) _Row(label: l.cardDetailSince, value: Fmt.fullDate(d.toLocal(), locale)),
      if (memberStatusLabel(l, card.status) case final s?) _Row(label: l.cardDetailStatus, value: s),
      // Hesaba bağlı iletişim, maskeli: yalnız burada (kart yüzünde paylaşılabilir ekran görüntüsünde değil).
      if (card.phoneMasked.isNotEmpty) _Row(label: l.cardDetailPhone, value: card.phoneMasked, mono: true),
      if (card.emailMasked.isNotEmpty) _Row(label: l.cardDetailEmail, value: card.emailMasked),
    ];
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l.cardDetailsTitle, padding: const EdgeInsets.only(left: 4, bottom: 10)),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[if (i > 0) Divider(height: 1, thickness: 1, color: p.line), rows[i]],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.mono = false, this.onCopy});

  final String label, value;
  final bool mono;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final valueStyle = mono
        ? AppTypography.number(14, weight: FontWeight.w800, color: p.ink).copyWith(letterSpacing: .4)
        : AppTypography.body(14, weight: FontWeight.w800, color: p.ink);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                ),
                const SizedBox(height: 2),
                SelectableText(value, style: valueStyle),
              ],
            ),
          ),
          if (onCopy != null)
            IconButton(
              onPressed: onCopy,
              tooltip: l.commonCopy,
              style: IconButton.styleFrom(backgroundColor: p.sf2, minimumSize: const Size(44, 44)),
              icon: AppIcon(AppIcons.copy, size: 18, color: p.ink, strokeWidth: 2.2),
            ),
        ],
      ),
    );
    return MergeSemantics(child: row);
  }
}

/// Üyelik durumunun metni; bilinmiyorsa `null` (gösterilmez).
String? memberStatusLabel(AppLocalizations l, MemberStatus s) => switch (s) {
  MemberStatus.active => l.cardStatusActive,
  MemberStatus.suspended => l.cardStatusSuspended,
  MemberStatus.banned => l.cardStatusBanned,
  MemberStatus.unknown => null,
};

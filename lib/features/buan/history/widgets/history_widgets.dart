import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_transaction.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_icons.dart';

/// "BUGÜN" / "DÜN" / "14 EKİM" gün başlığı metni.
String historyDayLabel(BuildContext context, DateTime day, {DateTime? now}) {
  final l = context.l10n;
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final diff = today.difference(day).inDays;
  if (diff == 0) return context.upper(l.buanHistoryToday);
  if (diff == 1) return context.upper(l.buanHistoryYesterday);
  final locale = Localizations.localeOf(context).languageCode;
  return context.upper(Fmt.pattern('MMMMd', locale).format(day));
}

/// Ay özeti: yeşil kazanç + mor harcama kartları.
class HistorySummary extends StatelessWidget {
  const HistorySummary({super.key, required this.summary});

  final BuanMonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final month = Fmt.pattern('MMMM', Localizations.localeOf(context).languageCode).format(summary.month);
    return Row(
      children: [
        Expanded(
          child: _Card(label: l.buanHistoryMonthEarned(month), value: Fmt.signed(summary.earned), bg: p.grnS, fg: p.grnT),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Card(label: l.buanHistoryMonthSpent(month), value: Fmt.signed(-summary.spent.abs()), bg: p.purS, fg: p.purT),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.label, required this.value, required this.bg, required this.fg});

  final String label, value;
  final Color bg, fg;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.body(12, weight: FontWeight.w800, color: fg),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, maxLines: 1, style: AppTypography.number(24, color: fg)),
          ),
        ],
      ),
    ),
  );
}

class HistoryDayHeader extends StatelessWidget {
  const HistoryDayHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: AppTypography.body(13, weight: FontWeight.w900, color: context.palette.mut).copyWith(letterSpacing: .6),
      ),
    ),
  );
}

/// BU'AN geçmişi satırının tür etiketi (sitedeki `gecmisTuruEtiketi`): görev "Görev", bonus türüne göre ("Seri
/// bonusu", "Seviye bonusu" …), tanınmayan bonus türü "Bonus". Program tamamlama bu listede gelmez.
String historyKindLabel(BuildContext context, BuanTransaction tx) {
  final l = context.l10n;
  return switch (tx.source) {
    BuanTxSource.buan => l.buanGecmisTurGorev,
    BuanTxSource.program => l.pointsSourceProgram,
    BuanTxSource.bonus => switch (tx.bonusKind) {
      BuanBonusKind.streak => l.buanGecmisTurSeri,
      BuanBonusKind.level => l.puanBonusLevel,
      BuanBonusKind.badge => l.puanBonusBadge,
      BuanBonusKind.league => l.puanBonusLeague,
      BuanBonusKind.opportunity => l.puanBonusOpportunity,
      null => l.puanBonus,
    },
  };
}

/// BU'AN geçmişi satırının durum etiketi (sitedeki `GECMIS_DURUMU_ETIKETI`).
String historyStatusLabel(BuildContext context, BuanTxStatus status) {
  final l = context.l10n;
  return switch (status) {
    BuanTxStatus.done => l.buanGecmisDurumYazildi,
    BuanTxStatus.queued => l.buanGecmisDurumYazilacak,
    BuanTxStatus.pending => l.buanTxPending,
    BuanTxStatus.rejected => l.buanTxRejected,
    BuanTxStatus.failed => l.buanGecmisDurumYazilamadi,
  };
}

/// Zaman çizelgesi satırı: + yeşil yukarı ok / − mor aşağı ok ve işaret karakteri.
///
/// [history] → BU'AN geçmişi (sitedeki Geçmiş sekmesi): her kazanç satırında tür etiketi ([historyKindLabel]) ve durum
/// ([historyStatusLabel], "Puan yüklendi" dahil); ret gerekçesi yalnız reddedilen görevde "Gerekçe: …" (bonusta yok).
class TransactionRow extends StatelessWidget {
  const TransactionRow({super.key, required this.tx, this.history = false});

  final BuanTransaction tx;
  final bool history;

  @override
  Widget build(BuildContext context) {
    if (history) return _row(context, meta: _historyMeta(context), note: _historyNote(context));
    final l = context.l10n;
    // Onay bekleyen, reddedilen ya da yüklenemeyen puan henüz cüzdanda değil → soluk tutar ve durum etiketi.
    final status = switch (tx.status) {
      BuanTxStatus.done => null,
      BuanTxStatus.queued => l.buanTxQueued,
      BuanTxStatus.pending => l.buanTxPending,
      BuanTxStatus.rejected => l.buanTxRejected,
      BuanTxStatus.failed => l.buanTxFailed,
    };
    final time = Fmt.time(tx.createdAt.toLocal(), Localizations.localeOf(context).languageCode);
    // Puanlarım satırları: program tamamlama ödülü, bonus (seri, seviye, rozet, lig) ve çocuğun hesabına yazılan puan ayrıca belirtilir.
    final meta = [
      time,
      ?switch (tx.source) {
        BuanTxSource.buan => null,
        BuanTxSource.program => l.pointsSourceProgram,
        BuanTxSource.bonus => switch (tx.bonusKind) {
          BuanBonusKind.streak => l.puanBonusStreak,
          BuanBonusKind.level => l.puanBonusLevel,
          BuanBonusKind.badge => l.puanBonusBadge,
          BuanBonusKind.league => l.puanBonusLeague,
          BuanBonusKind.opportunity => l.puanBonusOpportunity,
          null => l.puanBonus,
        },
      },
      if (tx.forChild) l.pointsForChild,
      ?status,
    ].join(' · ');
    return _row(context, meta: meta, note: tx.note);
  }

  /// Geçmiş satırının alt metni: saat · tür · durum. Harcama satırı (yalnız mock) tür ve durum taşımaz.
  String _historyMeta(BuildContext context) => [
    Fmt.time(tx.createdAt.toLocal(), Localizations.localeOf(context).languageCode),
    if (tx.isEarn) ...[historyKindLabel(context, tx), historyStatusLabel(context, tx.status)],
  ].join(' · ');

  String? _historyNote(BuildContext context) => switch (tx) {
    BuanTransaction(source: BuanTxSource.buan, status: BuanTxStatus.rejected, :final note?) => context.l10n.buanGecmisRet(note),
    _ => null,
  };

  Widget _row(BuildContext context, {required String meta, required String? note}) {
    final p = context.palette;
    final l = context.l10n;
    final earn = tx.isEarn;
    final settled = tx.status == BuanTxStatus.done || tx.status == BuanTxStatus.queued;
    final c = !settled ? p.mut : (earn ? p.grnT : p.purT);
    final amount = Fmt.number(tx.amount.abs());
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: earn ? p.grnS : p.purS, borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: AppIcon(earn ? BuanIcons.arrowUp : BuanIcons.arrowDown, size: 20, color: c, strokeWidth: 2.6),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.title,
                      style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(meta, style: AppTypography.body(12, color: p.mut)),
                    if (note != null) ...[const SizedBox(height: 2), Text(note, style: AppTypography.body(12, color: p.mut))],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              label: earn ? l.buanHistoryEarnSemantics(amount) : l.buanHistorySpendSemantics(amount),
              excludeSemantics: true,
              child: Text(Fmt.signed(tx.amount), maxLines: 1, softWrap: false, style: AppTypography.number(16, color: c)),
            ),
          ],
        ),
      ),
    );
  }
}

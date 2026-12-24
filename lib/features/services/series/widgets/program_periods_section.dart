import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/registration_notice.dart';
import '../../widgets/staff_only_parts.dart';
import '../../widgets/svc_navigation.dart';
import '../view_model/program_periods_view_model.dart';

/// Program / etkinlik detayında "Diğer dönemler" (seri). [seriesId] yoksa istek atılmaz.
///
/// TODO(varsayım): Sitede seçilen dönemler aynı başvuruda birlikte kaydedilir; mobilde sepet tek kayıt taşıdığı için
/// her dönem kendi detayından ayrı başvurulur.
class ProgramPeriodsSection extends StatelessWidget {
  const ProgramPeriodsSection({
    super.key,
    required this.programId,
    required this.seriesId,
    this.padding = const EdgeInsets.only(top: 16),
    this.fold,
  });

  final String programId;
  final String? seriesId;
  final EdgeInsetsGeometry padding;

  /// Verilirse bölüm başlıksız çizilip buna sarılır (program sayfasında "Ayrıntılar" altındaki açılır satır). Dönem
  /// yoksa hiç çizilmez.
  final Widget Function(String title, Widget child)? fold;

  @override
  Widget build(BuildContext context) {
    if (seriesId == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey('periods-$programId'),
      create: (_) => ProgramPeriodsViewModel(sl<FacilityRepository>(), programId)..load(),
      child: _Body(padding: padding, fold: fold),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.padding, this.fold});

  final EdgeInsetsGeometry padding;
  final Widget Function(String title, Widget child)? fold;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final periods = context.watch<ProgramPeriodsViewModel>().periods;
    if (periods.isEmpty) return const SizedBox.shrink();
    final wrap = fold;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wrap == null) ...[
          Semantics(header: true, child: Text(l.kytOtherPeriods, style: AppTypography.display(20, color: p.ink))),
          const SizedBox(height: 4),
        ],
        Text(l.kytOtherPeriodsHint, style: AppTypography.body(13, color: p.mut)),
        const SizedBox(height: 10),
        for (var i = 0; i < periods.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _PeriodRow(period: periods[i]),
        ],
      ],
    );
    if (wrap != null) return wrap(l.kytOtherPeriods, content);
    return Padding(padding: padding, child: content);
  }
}

class _PeriodRow extends StatelessWidget {
  const _PeriodRow({required this.period});

  final ProgramPeriod period;

  String _dates(BuildContext context) {
    final f = Fmt.pattern('d MMM', Localizations.localeOf(context).toString());
    final s = period.startsOn, e = period.endsOn;
    if (s == null) return '';
    return e == null || e == s ? f.format(s) : '${f.format(s)} – ${f.format(e)}';
  }

  void _open(BuildContext context) =>
      period.isEvent ? context.push(Routes.event(period.id)) : openSessions(context, period.id);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final badge = registrationBadge(context, period.registration);
    final meta = [period.termLabel, _dates(context), period.placeName].where((s) => s.isNotEmpty).join(' · ');
    return AppCard(
      onTap: () => _open(context),
      color: p.sf2,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(period.title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(meta, style: AppTypography.body(12, color: p.mut)),
                ],
                if (badge != null || period.registration.staffOnly) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (period.registration.staffOnly) const StaffOnlyTag(fontSize: 11),
                      if (badge != null) TagBadge(label: badge, background: p.sf, foreground: p.ink, fontSize: 11),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppIcon(AppIcons.chevronRight, size: 18, color: p.mut),
        ],
      ),
    );
  }
}

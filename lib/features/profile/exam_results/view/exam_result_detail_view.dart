import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/exam_result.dart';
import '../../../../data/repositories/exam_result_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/safe_html_text.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_icons.dart';
import '../../widgets/profile_ui.dart';
import '../exam_result_format.dart';
import '../view_model/exam_results_view_model.dart';

/// Rapor adresini açan işlev (testte değiştirilir); açılamazsa false.
typedef ExamReportLauncher = Future<bool> Function(Uri url);

Future<bool> _launchExternally(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// Profil › Sınav Sonuçlarım › sonuç (`/profil/sinav-sonuclarim/{id}`). Kurumun kapattığı ya da boş bıraktığı alan
/// çizilmez. Sonuç bilgi amaçlıdır: başarı / başarısızlık rengi ve "kazandı / kaybetti" metni yok.
class ExamResultDetailView extends StatelessWidget {
  const ExamResultDetailView({super.key, required this.id, this.launcher = _launchExternally});

  final String id;
  final ExamReportLauncher launcher;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ExamResultDetailViewModel(sl<ExamResultRepository>(), id)..load(),
    child: _Body(launcher: launcher),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.launcher});

  final ExamReportLauncher launcher;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ExamResultDetailViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.exrTitle),
          Expanded(
            child: vm.notFound
                ? EmptyState(
                    title: l.exrNotFoundTitle,
                    message: l.exrNotFoundBody,
                    ctaLabel: l.exrAll,
                    onCta: () => context.canPop() ? context.pop() : context.go(Routes.examResults),
                  )
                : ViewStateBuilder<ExamResultDetail>(
                    state: vm.state,
                    onRetry: vm.load,
                    skeleton: (_) => const ProfileListSkeleton(blocks: [160, 120]),
                    builder: (context, detail, {required offline}) => RefreshIndicator(
                      onRefresh: vm.refresh,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                        children: [
                          if (offline) const OfflineBanner(),
                          _Heading(exam: detail.exam),
                          if (detail.hasOutcome) ...[const SizedBox(height: 16), _OutcomeCard(detail: detail)],
                          if (detail.note case final note?) ...[
                            const SizedBox(height: 12),
                            _Section(
                              title: l.exrNote,
                              child: Text(note, style: AppTypography.body(14, color: context.palette.ink, height: 1.45)),
                            ),
                          ],
                          if (detail.fields.isNotEmpty) ...[const SizedBox(height: 12), _FieldsCard(fields: detail.fields)],
                          if (detail.hasReport) ...[
                            const SizedBox(height: 16),
                            AppButton(
                              label: l.exrReportOpen,
                              icon: ProfileIcons.document,
                              busy: vm.openingReport,
                              onPressed: () => _openReport(context, vm),
                            ),
                          ],
                          if (detail.generalText case final text?) ...[
                            const SizedBox(height: 16),
                            _Section(title: l.exrGeneral, child: SafeHtmlText(text, color: context.palette.ink)),
                          ],
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Adres kısa ömürlüdür: her dokunuşta yeniden istenir, telefonun PDF görüntüleyicisinde açılır.
  Future<void> _openReport(BuildContext context, ExamResultDetailViewModel vm) async {
    final failed = context.l10n.exrReportFailed;
    final r = await vm.reportUrl();
    if (r == null || !context.mounted) return;
    var ok = false;
    if (r case Success(:final data)) {
      try {
        ok = await launcher(data);
      } on Object {
        ok = false; // görüntüleyici yok
      }
    }
    if (!ok && context.mounted) showProfileSnack(context, failed);
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.exam});

  final ExamResult exam;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final subtitle = ExamResultFormat.subtitle(exam, Localizations.localeOf(context).languageCode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(exam.examName, style: AppTypography.sectionTitle.copyWith(color: p.ink))),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(subtitle, style: AppTypography.body(13, color: p.mut)),
        ],
        const SizedBox(height: 4),
        Text(
          exam.childName == null ? l.exrOwn : l.exrChild(exam.childName!),
          style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink),
        ),
      ],
    );
  }
}

/// Yüzey kartı: başlık + içerik.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: AppTypography.cardTitle.copyWith(color: p.ink))),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _OutcomeCard extends StatelessWidget {
  const _OutcomeCard({required this.detail});

  final ExamResultDetail detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final score = detail.score;
    return _Section(
      title: detail.typeName ?? l.exrOutcome,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (score != null) _Stat(label: l.exrScore, value: Text(ExamResultFormat.number(score), style: AppTypography.number(26, color: p.ink))),
          if (score != null && detail.hasRank) const SizedBox(height: 12),
          if (detail.hasRank)
            _Stat(
              label: l.exrRank,
              value: Text(
                l.exrRankText(ExamResultFormat.number(detail.rank!), ExamResultFormat.number(detail.participantCount!)),
                style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
              ),
            ),
          if (detail.typeText case final text?) ...[
            if (score != null || detail.hasRank) const SizedBox(height: 14),
            SafeHtmlText(text, color: context.palette.ink),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.body(12, weight: FontWeight.w800, color: context.palette.mut)),
        const SizedBox(height: 2),
        value,
      ],
    ),
  );
}

class _FieldsCard extends StatelessWidget {
  const _FieldsCard({required this.fields});

  final List<ExamResultField> fields;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = Localizations.localeOf(context).languageCode;
    return _Section(
      title: context.l10n.exrFields,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, f) in fields.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${f.name}: ', style: AppTypography.body(14, color: p.mut)),
                    TextSpan(text: ExamResultFormat.field(f, locale), style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

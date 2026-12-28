import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/base/base_view.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/di/locator.dart';
import '../../../../../core/network/api_endpoints.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/haptics.dart';
import '../../../../../core/utils/image_sizing.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../data/repositories/buan_repository.dart';
import '../../../../../l10n/l10n.dart';
import '../../../widgets/buan_skeleton.dart';
import '../../../widgets/task_card.dart';
import '../view_model/task_detail_view_model.dart';
import '../widgets/survey_task_intro.dart';
import '../widgets/task_detail_parts.dart';

/// E13 · Genel görev detayı — kendi akışı olmayan görevler (`/buan/gorev/:id`).
class TaskDetailView extends StatelessWidget {
  const TaskDetailView({super.key, required this.taskId});

  final String taskId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey(taskId),
    create: (_) => TaskDetailViewModel(sl<BuanRepository>(), taskId: taskId)..load(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final TaskDetailViewModel _vm = context.read<TaskDetailViewModel>();
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onVm);
  }

  void _onVm() {
    if (!mounted) return;
    if (_vm.error case final e?) {
      _vm.clearError();
      _snack(errorMessageOf(context, e));
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _complete() async {
    final l = context.l10n;
    final action = _vm.primaryAction;
    final ok = await _vm.complete();
    if (!ok || !mounted) return;
    // Tekrarlı görevde (Haftada 3) sonraki beyan yeni metinle yazılır; görünüm modeldeki metin de sıfırlandı.
    _text.clear();
    Haptics.medium();
    _snack(switch ((action, _vm.awarded)) {
      (TaskPrimaryAction.report, final points?) when points > 0 => l.buanTaskEarnedToast(points),
      (TaskPrimaryAction.apply, _) => l.buanTaskAppliedToast,
      _ => l.buanTaskDeclaredToast,
    });
  }

  Future<void> _openBiko() async {
    if (!await _launch(_vm.bikoUri) && mounted) _snack(context.l10n.buanTaskBikoFail);
  }

  /// Canlı görevin dış bağlantısı. Bursa Hesabı'na yalnız giriş/üyelik için gidilir: oraya giden bağlantı Hesap
  /// Ayarları'nı açar.
  Future<void> _openLink(Uri uri) async {
    if (ApiConfig.isBursaHesap(uri)) {
      unawaited(context.push(Routes.settings));
      return;
    }
    if (!await _launch(uri) && mounted) _snack(context.l10n.buanTaskLinkFail);
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      return false;
    }
  }

  /// Eylemin ekranı (ör. görevin anketi); dönünce görev sessizce yeniden okunur (anket yanıtlandıysa "bitti" ya da
  /// "onay bekliyor").
  Future<void> _openRoute() async {
    final route = _vm.primaryRoute;
    if (route == null) return;
    await context.push<Object?>(route);
    if (mounted) unawaited(_vm.reloadAfterReturn());
  }

  void _primary() {
    switch (_vm.primaryAction) {
      case TaskPrimaryAction.declare || TaskPrimaryAction.apply || TaskPrimaryAction.report:
        _complete();
      case TaskPrimaryAction.openBiko:
        _openBiko();
      case TaskPrimaryAction.openIdea || TaskPrimaryAction.openSurveys || TaskPrimaryAction.openQrScan || TaskPrimaryAction.openInvite:
        _openRoute();
      case TaskPrimaryAction.none:
        break;
    }
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TaskDetailViewModel>();
    final l = context.l10n;
    final p = context.palette;
    final isNotFound = vm.state is ViewError<BuanTask> && (vm.state as ViewError<BuanTask>).error is NotFoundException;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          AppBackHeader(title: vm.task?.title ?? l.buanTabEarn, titleSize: 24),
          Expanded(
            child: isNotFound
                ? EmptyState(title: l.buanTaskNotFoundTitle, message: l.buanTaskNotFoundMessage)
                : ViewStateBuilder<BuanTask>(
                    state: vm.state,
                    onRetry: vm.load,
                    skeleton: (_) =>
                        MediaQuery.removePadding(context: context, removeTop: true, child: const BuanSkeleton(rows: 4, rowHeight: 90)),
                    builder: (context, task, {required offline}) =>
                        _Content(task: task, offline: offline, text: _text, onPrimary: _primary, onLink: _openLink),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.task, required this.offline, required this.text, required this.onPrimary, required this.onLink});

  final BuanTask task;
  final bool offline;
  final TextEditingController text;
  final VoidCallback onPrimary;
  final ValueChanged<Uri> onLink;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TaskDetailViewModel>();
    final l = context.l10n;
    final action = vm.primaryAction;
    final cta = switch (action) {
      TaskPrimaryAction.declare => l.buanTaskFollowCta,
      TaskPrimaryAction.apply => l.buanTaskVolunteerCta,
      TaskPrimaryAction.report => l.buanTaskDeclareCta,
      TaskPrimaryAction.openBiko => l.buanTaskBikoCta,
      TaskPrimaryAction.openIdea => l.buanTaskIdeaCta,
      TaskPrimaryAction.openSurveys => task.surveyTemplateId == null ? l.buanTaskSurveysCta : l.taskSurveyOpenCta,
      TaskPrimaryAction.openQrScan => l.buanTaskQrCta,
      TaskPrimaryAction.openInvite => l.buanTaskInviteCta,
      TaskPrimaryAction.none => null,
    };
    final hint = switch (action) {
      TaskPrimaryAction.declare => l.buanTaskFollowHint,
      TaskPrimaryAction.report => task.needsApproval ? l.buanTaskDeclareHintApproval : l.buanTaskDeclareHintInstant,
      TaskPrimaryAction.openBiko => l.buanTaskBikoHint,
      _ when task.automatic => l.buanTaskAuto(buanTaskAutoHow(l, task)),
      _ => null,
    };
    final caps = buanTaskCaps(l, task);
    // Anket görevinin kendi tanıtım düzeni var; öteki görevler genel düzende.
    final survey = task.type == BuanTaskType.survey && task.automatic;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
              if (survey) SurveyTaskIntro(task: task),
              if (task.imageUrl case final url? when !survey) ...[
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.lg),
                    child: CachedNetworkImage(
                      imageUrl: url,
                      height: 160,
                      fit: BoxFit.cover,
                      memCacheWidth: imageCacheWidth(context, height: 160),
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!survey) ...[
                TaskDetailHeader(task: task),
                const SizedBox(height: 14),
                TaskStatusBox(task: task, hint: hint),
              ],
              if (!survey && task.automatic && task.needsApproval && task.status == BuanTaskStatus.available) ...[
                const SizedBox(height: 8),
                Text(l.buanTaskAutoApproval, style: AppTypography.body(12, color: context.palette.mut)),
              ],
              if (vm.linkUri case final uri?) ...[
                const SizedBox(height: 12),
                AppButton(
                  label: l.buanTaskOpenLink,
                  icon: AppIcons.globe,
                  variant: AppButtonVariant.outlineInk,
                  onPressed: () => onLink(uri),
                ),
              ],
              if (action == TaskPrimaryAction.report && task.requiresText) ...[
                const SizedBox(height: 16),
                AppTextField(
                  label: l.buanTaskTextLabel,
                  // En az karakter kuralı alanın ipucunda da: alana gelince okunur (WCAG 3.3.2).
                  hint: '${l.buanTaskTextHint}. ${l.buanTaskTextRequired(TaskDetailViewModel.minTextLength)}',
                  controller: text,
                  maxLines: 4,
                  enabled: !vm.submitting,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  inputFormatters: [LengthLimitingTextInputFormatter(TaskDetailViewModel.maxTextLength)],
                  onChanged: vm.setText,
                ),
                const SizedBox(height: 6),
                Text(l.buanTaskTextRequired(TaskDetailViewModel.minTextLength), style: AppTypography.body(12, color: context.palette.mut)),
              ],
              if (task.frequency case final f? when !survey && f.isNotEmpty) ...[const SizedBox(height: 12), TaskFrequencyLine(frequency: f)],
              if (!survey && caps != null) ...[const SizedBox(height: 8), TaskCapsLine(caps: caps)],
              if (!survey && task.steps.isNotEmpty) ...[
                const SizedBox(height: 20),
                TaskSection(
                  title: l.buanTaskDetailSteps,
                  children: [for (var i = 0; i < task.steps.length; i++) TaskStepRow(index: i + 1, text: task.steps[i])],
                ),
              ],
              if (!survey && task.rules.isNotEmpty) ...[
                const SizedBox(height: 20),
                TaskSection(
                  title: l.buanEarnSheetRules,
                  children: [for (final r in task.rules) TaskRuleRow(text: r)],
                ),
              ],
            ],
          ),
        ),
        if (cta != null)
          StickyBottomBar(
            child: action == TaskPrimaryAction.openBiko
                ? AppButton(label: cta, icon: AppIcons.share, onPressed: vm.submitting ? null : onPrimary)
                : AppButton.buan(label: cta, busy: vm.submitting, onPressed: vm.submitting || !vm.canSubmit ? null : onPrimary),
          ),
      ],
    );
  }
}

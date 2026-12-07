import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/my_rating.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/ratings_view_model.dart';

/// Puanlama sayfası (yıldız, yorum, isimsiz). true → kaydedildi.
/// Program/tesis/eğitmen ekranları da buradan açar.
Future<bool> showRateSheet(BuildContext context, {required RatingTarget target, required String targetId, String? lessonId, String? title}) async {
  final ok = await AppSheet.show<bool>(
    context,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => RateFormViewModel(sl<ProfileRepository>(), target: target, targetId: targetId, lessonId: lessonId)..load(),
      child: _RateForm(title: title),
    ),
  );
  return ok ?? false;
}

class _RateForm extends StatelessWidget {
  const _RateForm({this.title});

  final String? title;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RateFormViewModel>();
    final p = context.palette;
    final l = context.l10n;
    if (vm.loading) {
      return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(strokeWidth: 3)));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title ?? l.profileRateTitle, style: AppTypography.body(20, weight: FontWeight.w800, color: p.ink)),
        const SizedBox(height: 12),
        if (!vm.allowed) ...[
          InlineAlert(vm.deniedMessage ?? (vm.error != null ? errorMessageOf(context, vm.error!) : l.profileRateNotAllowed)),
        ] else ...[
          Semantics(
            label: l.profileRateStars(vm.score),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: l.profileRateStars(i),
                    iconSize: 36,
                    onPressed: () => vm.setScore(i),
                    icon: Icon(i <= vm.score ? Icons.star_rounded : Icons.star_outline_rounded, color: p.yel),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: vm.comment,
            maxLines: 4,
            maxLength: 1000,
            onChanged: (v) => vm.comment = v,
            decoration: InputDecoration(labelText: l.profileRateComment),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l.profileRateAnonymous, style: AppTypography.body(15, color: p.ink)),
            value: vm.anonymous,
            onChanged: vm.setAnonymous,
          ),
          if (vm.error case final e?) ...[const SizedBox(height: 8), InlineAlert(errorMessageOf(context, e))],
          const SizedBox(height: 12),
          AppButton(
            label: vm.isUpdate ? l.profileRateUpdate : l.profileRateSend,
            busy: vm.submitting,
            onPressed: vm.score < 1
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    if (await vm.submit()) nav.pop(true);
                  },
          ),
        ],
      ],
    );
  }
}

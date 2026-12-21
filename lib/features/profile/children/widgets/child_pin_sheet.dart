import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/child_detail_view_model.dart';
import 'child_detail_sections.dart' show childManagementErrorText;

/// PIN belirle / değiştir (sitede `CocukPinDiyalogu.vue`): 4–6 rakam, iki kez, gizli; ön denetim (aynı/ardışık)
/// ekranda, kesin karar sunucuda. Kaydedilince true döner.
Future<bool> showChildPinSheet(BuildContext context, ChildDetailViewModel vm, {required String name, required bool change}) async =>
    await AppSheet.show<bool>(context, builder: (_) => ChildPinForm(vm: vm, name: name, change: change)) ?? false;

class ChildPinForm extends StatefulWidget {
  const ChildPinForm({super.key, required this.vm, required this.name, required this.change});

  final ChildDetailViewModel vm;
  final String name;
  final bool change;

  @override
  State<ChildPinForm> createState() => _ChildPinFormState();
}

class _ChildPinFormState extends State<ChildPinForm> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  ChildPinIssue? _issue;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (widget.vm.savingPin) return;
    FocusScope.of(context).unfocus();
    final issue = await widget.vm.setPin(_pin.text, _confirm.text);
    if (!mounted) return;
    if (issue == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _issue = issue);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final formatters = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(ChildDetailViewModel.pinMax)];
    // Sitedeki gibi ön denetim sorunu ikinci alanın altında, sunucu hatası formun altında.
    final fieldError = switch (_issue) {
      ChildPinIssue.length => l.childPinLength,
      ChildPinIssue.same => l.childPinSame,
      ChildPinIssue.sequential => l.childPinSequential,
      ChildPinIssue.mismatch => l.childPinMismatch,
      _ => null,
    };
    final error = widget.vm.pinError;
    final formError = switch (_issue) {
      ChildPinIssue.weak => l.childErrorPinInvalid,
      ChildPinIssue.other when error != null => childManagementErrorText(context, error, fallback: l.childPinFailed),
      _ => null,
    };
    return ListenableBuilder(
      listenable: widget.vm,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.change ? l.childPinChangeTitle(widget.name) : l.childPinSetTitle(widget.name),
              style: AppTypography.display(24, height: 1.1, color: p.ink),
            ),
          ),
          const SizedBox(height: 10),
          Text(l.childPinIntro, style: AppTypography.body(15, color: p.mut, height: 1.4)),
          const SizedBox(height: 16),
          AppTextField(
            key: const Key('childPinNew'),
            label: l.childPinNew,
            controller: _pin,
            obscure: true,
            keyboardType: TextInputType.number,
            inputFormatters: formatters,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 4),
          Text(l.childPinHint, style: AppTypography.body(12, color: p.mut)),
          const SizedBox(height: 12),
          AppTextField(
            key: const Key('childPinConfirm'),
            label: l.childPinRepeat,
            controller: _confirm,
            obscure: true,
            keyboardType: TextInputType.number,
            inputFormatters: formatters,
            autofillHints: const [AutofillHints.newPassword],
            errorText: fieldError,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => unawaited(_save()),
          ),
          if (formError != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(formError, key: const Key('childPinError'), style: AppTypography.body(13, weight: FontWeight.w700, color: p.errorText)),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(
            key: const Key('childPinSave'),
            label: l.childPinSave,
            busy: widget.vm.savingPin,
            onPressed: widget.vm.savingPin ? null : () => unawaited(_save()),
          ),
        ],
      ),
    );
  }
}

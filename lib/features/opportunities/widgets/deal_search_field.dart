import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/opportunity_list_view_model.dart';

/// Fırsatlar › arama kutusu (site `/firsatlar?ara=`): başlıkta ya da firma adında arar. Yazma durunca [onChanged],
/// klavyedeki "Ara" ve çarpı [onSubmitted] ile hemen. [applied] dışarıdan temizlenince kutu da boşalır.
class DealSearchField extends StatefulWidget {
  const DealSearchField({super.key, required this.applied, required this.onChanged, required this.onSubmitted});

  /// Listeye uygulanan arama metni.
  final String applied;
  final ValueChanged<String> onChanged, onSubmitted;

  @override
  State<DealSearchField> createState() => _DealSearchFieldState();
}

class _DealSearchFieldState extends State<DealSearchField> {
  late final _controller = TextEditingController(text: widget.applied);

  @override
  void didUpdateWidget(DealSearchField old) {
    super.didUpdateWidget(old);
    if (widget.applied.isEmpty && old.applied.isNotEmpty) _controller.clear();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onSubmitted('');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      // En az 48 / 56 px; büyük yazıda alan uzar, ipucu kırpılmaz (WCAG 1.4.4).
      child: Container(
        constraints: BoxConstraints(minHeight: easy ? 56 : 48),
        padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: BorderRadius.circular(easy ? 28 : 24),
          border: Border.all(color: p.borderStrong, width: 1.5),
        ),
        child: Row(
          children: [
            AppIcon(AppIcons.search, size: 18, color: p.mut),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                label: l.oppSearchLabel,
                textField: true,
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  maxLength: OpportunityListViewModel.maxSearch,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                  cursorColor: p.teal,
                  style: AppTypography.body(easy ? 17 : 15, color: p.ink),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    counterText: '',
                    // 13 + satır + 13 ≥ 48 dp: alanın kendisi de dokunma hedefi (Android 48 dp).
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: l.oppSearchHint,
                    hintStyle: AppTypography.body(easy ? 17 : 15, color: p.mut),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: _controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: 12)
                  : Pressable(
                      onTap: _clear,
                      scale: PressScale.small,
                      circle: true,
                      semanticLabel: l.searchClearField,
                      child: ExcludeSemantics(
                        child: SizedBox.square(
                          dimension: AppSpacing.minTouch,
                          child: Center(child: AppIcon(AppIcons.close, size: 16, color: p.ink, strokeWidth: 2.6)),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

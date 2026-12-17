import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/view_state.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/cart_item_sent_view_model.dart';

/// Kalemin "Gönderdiklerin" alt sayfasını açar.
Future<void> showCartItemSent(BuildContext context, String cartItemId) => AppSheet.show<void>(
  context,
  builder: (_) => ChangeNotifierProvider(
    create: (_) => CartItemSentViewModel(sl<CartRepository>(), cartItemId)..load(),
    child: const _Body(),
  ),
);

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CartItemSentViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final state = vm.state;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.kytCartSentTitle, style: AppTypography.display(22, color: p.ink))),
        const SizedBox(height: 12),
        switch (state) {
          ViewSuccess(:final data) => _Content(data: data),
          // Yükleme bitince boş / hata sonucu ekran okuyucuya söylenir (WCAG 4.1.3).
          ViewEmpty() => Semantics(liveRegion: true, child: Text(l.kytCartNothing, style: AppTypography.body(14, color: p.mut))),
          ViewError(:final error) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(liveRegion: true, child: Text(errorMessageOf(context, error), style: AppTypography.body(14, color: p.pinkT))),
              const SizedBox(height: 8),
              AppButton.outline(label: l.commonRetry, onPressed: vm.load),
            ],
          ),
          _ => Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 3, semanticsLabel: l.commonLoading)),
          ),
        },
        const SizedBox(height: 16),
        AppButton.text(label: l.commonClose, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.data});

  final CartItemSent data;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final answers = data.answers;
    final health = answers?.healthNote ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in answers?.answers ?? const []) _Line(label: a.label.isEmpty ? a.key : a.label, value: a.value),
        if (health.isNotEmpty) _Line(label: l.kytAnswersHealth, value: health),
        if (data.consents.isNotEmpty) ...[
          const SizedBox(height: 8),
          Semantics(header: true, child: Text(l.kytCartConsents, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink))),
          const SizedBox(height: 6),
          for (final c in data.consents)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  AppIcon(AppIcons.check, size: 16, color: p.grnT),
                  const SizedBox(width: 8),
                  Expanded(child: Text(c.title, style: AppTypography.body(14, color: p.ink))),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
          const SizedBox(height: 2),
          Text(value, style: AppTypography.body(14, color: p.ink)),
        ],
      ),
    );
  }
}

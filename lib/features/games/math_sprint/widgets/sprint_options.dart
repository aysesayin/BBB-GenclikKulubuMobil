import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/math_sprint_view_model.dart';

/// Dört büyük seçenek (2×2). Her köşe kendi yumuşak rengindedir; yanlış cevaptan sonra seçilen kırmızı ✕, doğru cevap
/// yeşil ✓ olur (çerçevenin işareti), ötekiler söner. Geri sayımda ve duraklatmada boş ve dokunulmaz.
class SprintOptions extends StatelessWidget {
  const SprintOptions({super.key, required this.vm, required this.onAnswer, required this.height});

  final MathSprintViewModel vm;
  final ValueChanged<int> onAnswer;

  /// Tek düğmenin yüksekliği (≥ 64).
  final double height;

  static const gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final q = vm.question;
    final live = vm.phase == SprintPhase.running && q != null;
    final options = live ? q.options : const <int?>[null, null, null, null];
    Widget cell(int i) => Expanded(
      child: SizedBox(
        height: height,
        child: _Option(index: i, value: options[i], vm: vm, onAnswer: live ? onAnswer : null),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            cell(0),
            const SizedBox(width: gap),
            cell(1),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: [
            cell(2),
            const SizedBox(width: gap),
            cell(3),
          ],
        ),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.index, required this.value, required this.vm, required this.onAnswer});

  final int index;

  /// null → boş (geri sayım, duraklatma).
  final int? value;
  final MathSprintViewModel vm;
  final ValueChanged<int>? onAnswer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final value = this.value;
    // Köşe renkleri: yumuşak zemin + aynı ailenin koyu yazısı (açık ve koyu temada ≥ 4,5:1).
    final (fill, ink) = [(p.tealS, p.teal), (p.purS, p.purT), (p.yelS, p.accentText), (p.pinkS, p.pinkT)][index % 4];
    final revealing = vm.revealing && value != null;
    final isAnswer = revealing && value == vm.question?.answer;
    final isPicked = revealing && value == vm.picked;
    final tone = value == null
        ? GameSurfaceTone.muted
        : isAnswer
        ? GameSurfaceTone.correct
        : isPicked
        ? GameSurfaceTone.wrong
        : revealing
        ? GameSurfaceTone.muted
        : GameSurfaceTone.plain;
    final plain = tone == GameSurfaceTone.plain;
    final label = value == null
        ? null
        : isAnswer
        ? l.gameSprintOptionCorrect(value)
        : isPicked
        ? l.gameSprintOptionWrong(value)
        : '$value';
    final answer = onAnswer;
    return GameSurface(
      tone: tone,
      color: plain ? fill : null,
      // Dokunulan düğmenin sınırı belirgin (≥ 3:1): köşenin koyu rengi.
      borderColor: plain ? ink : null,
      radius: AppRadii.tile,
      // Doğru cevap ✓, yanlış seçilen ✕ (yalnız renkle değil).
      mark: true,
      // Dokunuş cevaptır: titreşimi sonuç verir (doğru / yanlış).
      tapHaptic: false,
      semanticLabel: label,
      onTap: value == null || answer == null ? null : () => answer(value),
      child: value == null
          ? const SizedBox.expand()
          : Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$value',
                    maxLines: 1,
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                    style: AppTypography.number(34, color: plain ? ink : null),
                  ),
                ),
              ),
            ),
    );
  }
}

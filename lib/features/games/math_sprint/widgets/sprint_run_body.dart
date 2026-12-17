import 'package:flutter/material.dart';

import '../../widgets/frame/frame.dart';
import '../view_model/math_sprint_view_model.dart';
import 'sprint_hud.dart';
import 'sprint_options.dart';
import 'sprint_question_card.dart';

/// Koşu ekranı (geri sayım, koşu, duraklatma): üstte sayaçlar, ortada işlem kartı kalan alanı doldurur, altta 2×2
/// seçenekler. Ekrana sığar, kaydırmasızdır; alan içeriğin en küçük boyundan darsa (yatay ekran + büyük yazı) bütünü
/// kayar, hiçbir şey taşmaz. Yanlışta kart ve seçenekler sallanır.
class SprintRunBody extends StatelessWidget {
  const SprintRunBody({super.key, required this.vm, required this.onAnswer});

  final MathSprintViewModel vm;
  final ValueChanged<int> onAnswer;

  static const _gap = 14.0;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 2.0);
    // Düğme yazı ölçeğiyle biraz büyür (Kolay Mod 1.2 → ~86 px), en az 64.
    final optionHeight = 72 * scale.clamp(1.0, 1.25);
    // Kalan alanı doldur, sığmazsa kaydır: kart en az içeriği kadar (içerikler intrinsik boy verir).
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SprintHud(vm: vm),
                const SizedBox(height: _gap),
                Expanded(
                  child: GameShake(
                    trigger: vm.wrong,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: SprintQuestionCard(vm: vm)),
                        const SizedBox(height: _gap),
                        SprintOptions(vm: vm, onAnswer: onAnswer, height: optionHeight),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

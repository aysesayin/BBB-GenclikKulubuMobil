import '../../../../core/utils/formatters.dart';
import '../../../../l10n/l10n.dart';
import '../data/target_puzzle.dart';

/// Hedef Sayı'ya özgü çizgi ikonları (24×24, `AppIcon`) ve adım metinleri.
abstract final class TargetIcons {
  static const add = 'M12 5v14M5 12h14';
  static const subtract = 'M5 12h14';
  static const multiply = 'M6.5 6.5l11 11M17.5 6.5l-11 11';
  static const divide = 'M5 12h14M11 6.5a1 1 0 1 0 2 0a1 1 0 1 0-2 0M11 17.5a1 1 0 1 0 2 0a1 1 0 1 0-2 0';
  static const undo = 'M9 14L4 9l5-5M4 9h10.5a5.5 5.5 0 0 1 0 11H11';
  static const flag = 'M4 22v-7M4 15s1-1 4-1 5 2 8 2 4-1 4-1V3s-1 1-4 1-5-2-8-2-4 1-4 1z';

  static String of(TargetOp op) => switch (op) {
    TargetOp.add => add,
    TargetOp.subtract => subtract,
    TargetOp.multiply => multiply,
    TargetOp.divide => divide,
  };
}

/// İşlemin ekran okuyucu adı ("Çarpı").
String targetOpName(AppLocalizations l, TargetOp op) => switch (op) {
  TargetOp.add => l.gameTargetOpAdd,
  TargetOp.subtract => l.gameTargetOpSubtract,
  TargetOp.multiply => l.gameTargetOpMultiply,
  TargetOp.divide => l.gameTargetOpDivide,
};

/// Adımın sol yanı: "50 × 4 =".
String targetStepLeft(TargetStep s) => '${Fmt.number(s.a)} ${s.op.symbol} ${Fmt.number(s.b)} =';

/// Ekran okuyucu: "50 çarpı 4 eşittir 200".
String targetStepSpoken(AppLocalizations l, TargetStep s) =>
    l.gameTargetStepSpoken(Fmt.number(s.a), targetOpName(l, s.op).toLowerCase(), Fmt.number(s.b), Fmt.number(s.result));

/// Hedefe yakınlık satırı: "En yakın 425 · hedefe 12 kaldı" / "… hedefi 12 aştın" / "Tam isabet!".
String targetProximity(AppLocalizations l, {required int nearest, required int target}) {
  final d = nearest - target;
  if (d == 0) return l.gameTargetHit;
  return d < 0
      ? l.gameTargetBelow(Fmt.number(nearest), Fmt.number(-d))
      : l.gameTargetAbove(Fmt.number(nearest), Fmt.number(d));
}

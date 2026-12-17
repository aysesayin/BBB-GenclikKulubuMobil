import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../where_scoring.dart';

export 'where_hud.dart';
export 'where_question.dart';
export 'where_round_cards.dart';
export 'where_tier.dart';

/// "Nasıl oynanır?" adımları: ilk açılışta ve "?" düğmesinde aynı.
List<GameIntroStep> whereIntroSteps(AppLocalizations l) => [
  GameIntroStep(icon: AppIcons.camera, text: l.gameWhereIntro1),
  GameIntroStep(icon: AppIcons.pin, text: l.gameWhereIntro2),
  GameIntroStep(
    icon: AppIcons.trophy,
    text: l.gameWhereIntro3(l.gameWhereMeters(Fmt.number(WhereScoring.perfectMeters)), Fmt.number(WhereScoring.maxPerRound)),
  ),
];

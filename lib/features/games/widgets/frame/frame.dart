/// Oyunların ortak çerçevesi: üst şerit + gövde ([GameScaffold]), karo ([GameSurface]), sonuç ekranı
/// ([GameResultPanel]), oyun üstü bilgi çipi ([GameStatChip]), gizli parçanın boşluğunu bırakmayan sütun
/// ([GameGapColumn]), titreşim ([GameFeedback]), hareket ([GameShake], [GamePopIn], [GameCountUp]), "Nasıl oynanır?"
/// ([GameIntro]), kare tahtalı oyunun yerleşimi ([GameBoardLayout]), "doğru" şartı satırı / notu ([GameRuleHint],
/// [GameThresholdNote]) ve oyunun ikon / rengi ([GameLook]).
/// Kullanım: aynı klasördeki README.md.
library;

export 'game_board_layout.dart';
export 'game_feedback.dart';
export 'game_gap_column.dart';
export 'game_goal_line.dart';
export 'game_intro.dart';
export 'game_look.dart';
export 'game_motion.dart';
export 'game_result_panel.dart';
export 'game_rule_hint.dart';
export 'game_scaffold.dart';
export 'game_stat_chip.dart';
export 'game_surface.dart';
export 'game_threshold_note.dart';
export 'game_top_bar.dart';

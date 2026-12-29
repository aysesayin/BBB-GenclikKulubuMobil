import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/network/interceptors/mock_interceptor.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/daily_spin.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/photo_report.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/quiz.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/referral.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/steps.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/watch_video.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:flutter_test/flutter_test.dart';

Object? _data(String file) => (jsonDecode(File('assets/mock/$file').readAsStringSync()) as Map)['data'];

/// Mock dosyaları modellerle uyumlu mu ve MockInterceptor bunları buluyor mu?
void main() {
  test('mock JSON → model', () {
    expect(DailySpinStatus.fromJson(Json.map(_data('buan.daily-spin.json'))).slices, hasLength(8));
    expect(SpinResult.fromJson(Json.map(_data('buan.daily-spin.post.json'))).sliceIndex, 1);
    expect(WatchVideo.fromJson(Json.map(_data('buan.videos.current.json'))).reward, 1000);
    expect(VideoCompleteResult.fromJson(Json.map(_data('buan.videos._.complete.post.json'))).awarded, 1000);
    expect(StepsSummary.fromJson(Json.map(_data('buan.steps.json'))).week, hasLength(6));
    expect(StepsSummary.fromJson(Json.map(_data('buan.steps.post.json'))).awarded, 750);
    final quiz = Quiz.fromJson(Json.map(_data('buan.quizzes.active.json')));
    final answer = QuizAnswerResult.fromJson(Json.map(_data('buan.quizzes._.answers.post.json')));
    for (final q in quiz.questions) {
      expect(q.options.map((o) => o.id), contains(answer.correctOptionId), reason: q.id);
    }
    // Puan soru başına değil, bitişte (canlı `yarisma/tamamla` gibi); eşik yarışmadan gelir.
    expect(answer.awarded, 0);
    expect(quiz.passThreshold, 3);
    final quizResult = QuizResult.fromJson(Json.map(_data('buan.quizzes._.complete.post.json')));
    expect(quizResult.awarded, quiz.reward);
    expect(quizResult.passThreshold, quiz.passThreshold);
    expect(quizResult.passed, isNull, reason: 'mock geçişi ekrandaki doğru sayısından hesaplanır');
    expect(Referral.fromJson(Json.map(_data('buan.referral.json'))).invitees, hasLength(3));
    expect(Json.list(_data('photo-reports.types.json'), PhotoReportType.fromJson), hasLength(3));
    expect(Json.list(_data('photo-reports.mine.json'), PhotoReport.fromJson).map((r) => r.status), ReportStatus.values);
    expect(PhotoReport.fromJson(Json.map(_data('photo-reports.post.json'))).status, ReportStatus.pending);
    final games = Json.list(_data('games.json'), Game.fromJson);
    expect(games.map((g) => g.kind), [
      GameKind.dailyWord,
      GameKind.whereIsIt,
      GameKind.puzzle,
      GameKind.groups,
      GameKind.older,
      GameKind.wordSearch,
      GameKind.target,
      GameKind.sudoku,
      GameKind.speedTap,
      GameKind.mathSprint,
      GameKind.merge2048,
      GameKind.chess,
      GameKind.memory,
    ]);
    // Yalnız Günün Kelimesi ve Nerede Bu? puanlı: haftada 1, 100 BU'AN; diğer oyunlar puansız.
    expect({for (final g in games) g.id: (g.reward, g.playsPerDay, g.period)}, {
      GameIds.dailyWord: (100, 1, GamePeriod.week),
      GameIds.whereIsIt: (100, 1, GamePeriod.week),
      GameIds.puzzle: (0, null, GamePeriod.day),
      GameIds.groups: (0, null, GamePeriod.day),
      GameIds.older: (0, null, GamePeriod.day),
      GameIds.wordSearch: (0, null, GamePeriod.day),
      GameIds.target: (0, null, GamePeriod.day),
      GameIds.sudoku: (0, null, GamePeriod.day),
      GameIds.speedTap: (0, null, GamePeriod.day),
      GameIds.mathSprint: (0, null, GamePeriod.day),
      GameIds.merge2048: (0, null, GamePeriod.day),
      GameIds.chess: (0, null, GamePeriod.day),
      GameIds.memory: (0, null, GamePeriod.day),
    });
    expect(Tournament.fromJson(Json.map(_data('games.tournament.current.json'))).rank, 37);
    expect(GameScoreResult.fromJson(Json.map(_data('games._.score.post.json'))).awarded, 100);
    expect(TaskCompleteResult.fromJson(Json.map(_data('buan.tasks._.complete.post.json'))).status, BuanTaskStatus.pending);
    final groups = Json.list(Json.map(_data('buan.tasks.json'))['groups'], BuanTaskGroup.fromJson);
    final generic = [for (final g in groups) ...g.tasks].where(
      (t) => const {BuanTaskType.follow, BuanTaskType.volunteer, BuanTaskType.biko, BuanTaskType.idea}.contains(t.type),
    );
    expect(generic, isNotEmpty);
    for (final t in generic) {
      expect(t.rules, isNotEmpty, reason: t.id);
      expect(t.steps, isNotEmpty, reason: t.id);
    }
  });

  test('MockInterceptor aday dosyaları', () {
    expect(MockInterceptor.candidates('/buan/daily-spin', 'POST'), contains('assets/mock/buan.daily-spin.post.json'));
    expect(MockInterceptor.candidates('/buan/videos/vid-x/progress', 'POST'), contains('assets/mock/buan.videos._.progress.post.json'));
    expect(MockInterceptor.candidates('/buan/quizzes/quiz-1/answers', 'POST'), contains('assets/mock/buan.quizzes._.answers.post.json'));
    expect(MockInterceptor.candidates('/buan/quizzes/quiz-1/complete', 'POST'), contains('assets/mock/buan.quizzes._.complete.post.json'));
    expect(MockInterceptor.candidates('/games/game-hafiza/score', 'POST'), contains('assets/mock/games._.score.post.json'));
    expect(MockInterceptor.candidates('/photo-reports', 'POST'), contains('assets/mock/photo-reports.post.json'));
    expect(MockInterceptor.candidates('/buan/tasks/tsk-follow/complete', 'POST'), contains('assets/mock/buan.tasks._.complete.post.json'));
  });
}

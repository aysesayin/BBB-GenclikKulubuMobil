import 'package:go_router/go_router.dart';

import '../../../core/router/navigator_keys.dart';
import 'invite/view/invite_view.dart';
import 'photo_report/view/photo_report_view.dart';
import 'quiz/view/quiz_view.dart';
import 'spin/view/daily_spin_view.dart';
import 'steps/view/steps_view.dart';
import 'watch/view/watch_earn_view.dart';

/// E7–E12 görev ekranları — `/buan` altında, tam ekran (sekme çubuğu yok).
final List<RouteBase> buanTaskBranchRoutes = [
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'sans', builder: (_, _) => const DailySpinView()),
  // `?gorev=<kod>` → o izleme görevi; yoksa ilk yapılabilir video.
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'izle',
    builder: (_, state) => WatchEarnView(taskId: state.uri.queryParameters['gorev']),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'adim', builder: (_, _) => const StepsView()),
  // `?gorev=<kod>` → o bilgi yarışması görevi; yoksa ilk yapılabilir yarışma.
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'quiz',
    builder: (_, state) => QuizView(taskId: state.uri.queryParameters['gorev']),
  ),
  GoRoute(parentNavigatorKey: rootNavigatorKey, path: 'davet', builder: (_, _) => const InviteView()),
  // `?gorev=<kod>` → o fikir / fotoğraf görevinin sekmesi; `?tur=idea` → ilk "Fikir" sekmesi (mock tür kimliği).
  GoRoute(
    parentNavigatorKey: rootNavigatorKey,
    path: 'cek',
    builder: (_, state) => PhotoReportView(
      initialTypeId: state.uri.queryParameters['gorev'] ?? state.uri.queryParameters['tur'],
      initialKind: state.uri.queryParameters['tur'],
    ),
  ),
];

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/active_session.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/my_rating.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/ratings/view_model/ratings_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/sessions/view_model/sessions_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

void main() {
  late MockProfileRepository repo;

  setUpAll(() => registerFallbackValue(RatingTarget.program));
  setUp(() => repo = MockProfileRepository());

  group('SessionsViewModel', () {
    final sessions = [
      ActiveSession(id: 'eski', deviceType: 'WEB', lastUsed: DateTime(2026, 11, 1)),
      ActiveSession(id: 'bu', deviceType: 'MOBIL', lastUsed: DateTime(2026, 10, 1), isCurrent: true),
      ActiveSession(id: 'yeni', deviceType: 'WEB', lastUsed: DateTime(2026, 12, 1)),
    ];
    List<String> ids(SessionsViewModel vm) => (vm.state as ViewSuccess<List<ActiveSession>>).data.map((s) => s.id).toList();

    test('bu cihaz başta, sonra en son kullanılan; tek oturum kapatılır', () async {
      when(() => repo.sessions()).thenAnswer((_) async => Success(sessions));
      when(() => repo.closeSession('eski')).thenAnswer((_) async => const Success(null));
      final vm = SessionsViewModel(repo);
      await vm.load();
      expect(ids(vm), ['bu', 'yeni', 'eski']);
      expect(await vm.close('eski'), isTrue);
      expect(ids(vm), ['bu', 'yeni']);
    });

    test('diğerlerini kapat yalnız bu cihazı bırakır; hata listeyi korur', () async {
      when(() => repo.sessions()).thenAnswer((_) async => Success(sessions));
      when(() => repo.closeOtherSessions()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = SessionsViewModel(repo);
      await vm.load();
      expect(await vm.closeOthers(), isFalse);
      expect(vm.error, isA<NetworkException>());
      expect(ids(vm), hasLength(3));

      when(() => repo.closeOtherSessions()).thenAnswer((_) async => const Success(2));
      expect(await vm.closeOthers(), isTrue);
      expect(ids(vm), ['bu']);
      expect(vm.hasOthers, isFalse);
    });
  });

  group('RateFormViewModel', () {
    test('mevcut değerlendirmeyle dolar; gönderim güncelleme olarak gider', () async {
      when(() => repo.ratingEligibility(RatingTarget.program, 'p1', lessonId: any(named: 'lessonId'))).thenAnswer(
        (_) async => const Success(
          RatingEligibility(allowed: true, existing: (id: 'd1', score: 3, comment: 'iyi', anonymous: true)),
        ),
      );
      when(
        () => repo.rate(
          target: any(named: 'target'),
          targetId: any(named: 'targetId'),
          score: any(named: 'score'),
          lessonId: any(named: 'lessonId'),
          comment: any(named: 'comment'),
          anonymous: any(named: 'anonymous'),
        ),
      ).thenAnswer((_) async => const Success(null));
      final vm = RateFormViewModel(repo, target: RatingTarget.program, targetId: 'p1');
      await vm.load();
      expect((vm.score, vm.comment, vm.anonymous, vm.isUpdate), (3, 'iyi', true, true));
      vm
        ..setScore(5)
        ..comment = '  ';
      expect(await vm.submit(), isTrue);
      verify(() => repo.rate(target: RatingTarget.program, targetId: 'p1', score: 5, anonymous: true)).called(1);
    });

    test('hak yoksa gönderilmez', () async {
      when(() => repo.ratingEligibility(any(), any(), lessonId: any(named: 'lessonId'))).thenAnswer(
        (_) async => const Success(RatingEligibility(allowed: false, message: 'Katılım yok')),
      );
      final vm = RateFormViewModel(repo, target: RatingTarget.program, targetId: 'p1');
      await vm.load();
      vm.setScore(4);
      expect(vm.deniedMessage, 'Katılım yok');
      expect(await vm.submit(), isFalse);
    });
  });

  test('RatingsViewModel listeyi yükler', () async {
    when(() => repo.myRatings()).thenAnswer(
      (_) async => const Success([MyRating(id: 'd1', target: RatingTarget.facility, targetId: 't1', score: 4)]),
    );
    final vm = RatingsViewModel(repo);
    await vm.load();
    expect((vm.state as ViewSuccess<List<MyRating>>).data.single.id, 'd1');
  });
}

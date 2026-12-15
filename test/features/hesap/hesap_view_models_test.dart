import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/notifications/app_notification.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/consent.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/my_rating.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/survey.dart';
import 'package:bbb_genclik_kulubu_app/data/models/ratings/public_rating.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/consent_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/notification_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/rating_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/survey_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/notifications/unread_notifications.dart';
import 'package:bbb_genclik_kulubu_app/features/notifications/view_model/notifications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/consents/view_model/consents_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/surveys/view_model/survey_form_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/ratings/view_model/ratings_section_view_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Notifications extends Mock implements NotificationRepository {}

class _Surveys extends Mock implements SurveyRepository {}

class _Ratings extends Mock implements RatingRepository {}

class _Consents extends Mock implements ConsentRepository {}

/// Oturum durumu elle değiştirilen sahte [SessionController].
class _Session extends ChangeNotifier implements SessionController {
  _Session();
  bool auth = true;

  @override
  bool get isAuthenticated => auth;

  void set(bool v) {
    auth = v;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _page = RatingPage(
  average: 4.5,
  total: 3,
  items: [
    PublicRating(id: 'd1', score: 5, author: 'Ayşe K.', helpfulCount: 2),
    PublicRating(id: 'd2', score: 4),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(RatingTarget.program);
    registerFallbackValue(<SurveyAnswer>[]);
    registerFallbackValue(NotificationCategory.earn);
  });

  group('UnreadNotifications', () {
    late _Notifications repo;
    late _Session session;
    var count = 3;

    setUp(() {
      repo = _Notifications();
      session = _Session();
      count = 3;
      when(() => repo.unreadCount()).thenAnswer((_) async => Success(count));
    });

    UnreadNotifications build() => UnreadNotifications(repo, session: session, interval: const Duration(milliseconds: 20), observeLifecycle: false);

    test('dinleyen yokken sorulmaz; dinleyince hemen ve aralıkla sorulur, dinleyici gidince durur', () async {
      final u = build();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      verifyNever(() => repo.unreadCount());
      expect(u.count, isNull);

      void l() {}
      u.addListener(l);
      expect(u.polling, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(u.count, 3);
      final calls = verify(() => repo.unreadCount()).callCount;
      expect(calls, greaterThanOrEqualTo(2));

      u.removeListener(l);
      expect(u.polling, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      verifyNever(() => repo.unreadCount());
      u.dispose();
    });

    test('arka planda durur, öne gelince yenilenir', () async {
      final u = build();
      void l() {}
      u.addListener(l);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      u.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(u.polling, isFalse);
      count = 9;
      u.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(u.polling, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(u.count, 9);
      u.dispose();
    });

    test('zil yeniden bağlanınca sayı tazeyse hemen sorulmaz, eskiyse sorulur', () async {
      final u = UnreadNotifications(repo, session: session, interval: const Duration(milliseconds: 200), observeLifecycle: false);
      void l() {}
      u.addListener(l);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      verify(() => repo.unreadCount()).called(1);

      // Ana sayfada geri kaydırma: zil düşüp yeniden bağlanır.
      u.removeListener(l);
      u.addListener(l);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      verifyNever(() => repo.unreadCount());

      u.removeListener(l);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      u.addListener(l);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      verify(() => repo.unreadCount()).called(1);
      u.dispose();
    });

    test('iyimser eksiltme / temizleme; oturum kapanınca 0 ve durur, hata son sayıyı korur', () async {
      final u = build();
      void l() {}
      u.addListener(l);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      u.decrement();
      expect(u.count, 2);
      u.clear();
      expect(u.count, 0);

      when(() => repo.unreadCount()).thenAnswer((_) async => const Failure(NetworkException()));
      await u.refresh();
      expect(u.count, 0);

      session.set(false);
      expect(u.polling, isFalse);
      expect(u.count, 0);
      u.dispose();
    });
  });

  test('NotificationsViewModel: tümünü oku zili sıfırlar, satır açmak bir eksiltir', () async {
    final repo = _Notifications();
    final session = _Session();
    final items = [
      AppNotification(id: 'n1', category: NotificationCategory.earn, title: 'a', createdAt: DateTime(2026, 12, 1), unread: true),
      AppNotification(id: 'n2', category: NotificationCategory.event, title: 'b', createdAt: DateTime(2026, 12, 1), unread: true),
    ];
    when(() => repo.list(category: any(named: 'category'))).thenAnswer((_) async => Success(items));
    when(() => repo.read(any())).thenAnswer((_) async => const Success<void>(null));
    when(() => repo.readAll()).thenAnswer((_) async => const Success<void>(null));
    when(() => repo.unreadCount()).thenAnswer((_) async => const Success(2));
    final badge = UnreadNotifications(repo, session: session, observeLifecycle: false);
    await badge.refresh();
    final vm = NotificationsViewModel(repo, badge: badge);
    await vm.load();
    await vm.markRead('n1');
    expect(badge.count, 1);
    expect(await vm.readAll(), isTrue);
    expect(badge.count, 0);
    badge.dispose();
  });

  test('SurveyFormViewModel: anket.zaten_yanitlandi → form salt okunur, hata gösterilmez', () async {
    final repo = _Surveys();
    const form = SurveyForm(
      id: 'genel-1',
      title: 'Genel',
      general: true,
      questions: [SurveyQuestion(id: 's1', text: 'Puan', type: SurveyQuestionType.rating, mandatory: true)],
    );
    when(() => repo.form('genel-1')).thenAnswer((_) async => const Success(form));
    when(() => repo.submit(any(), any())).thenAnswer(
      (_) async => const Failure(ValidationException(code: SurveyFormViewModel.alreadyAnswered)),
    );
    final vm = SurveyFormViewModel(repo, 'genel-1');
    await vm.load();
    vm.setRating(form.questions.first, 4);
    expect(await vm.submit(), isFalse);
    expect(vm.state.dataOrNull!.answerable, isFalse);
    expect(vm.error, isNull);
    expect(vm.canSubmit, isFalse);
  });

  group('RatingsSectionViewModel', () {
    late _Ratings repo;

    setUp(() {
      repo = _Ratings();
      when(() => repo.list(any(), any(), page: any(named: 'page'), size: any(named: 'size'))).thenAnswer((_) async => const Success(_page));
    });

    RatingsSectionViewModel build() => RatingsSectionViewModel(repo, target: RatingTarget.program, targetId: 'p1');

    test('uç yoksa bölüm gizli', () async {
      when(() => repo.list(any(), any(), page: any(named: 'page'), size: any(named: 'size')))
          .thenAnswer((_) async => const Failure(UnavailableException()));
      final vm = build();
      await vm.load();
      expect(vm.hidden, isTrue);
    });

    test('daha fazla: sonraki sayfa eklenir, tekrar edenler atılır', () async {
      final vm = build();
      await vm.load();
      expect(vm.hasMore, isTrue);
      when(() => repo.list(any(), any(), page: 2, size: any(named: 'size'))).thenAnswer(
        (_) async => const Success(
          RatingPage(average: 4.5, total: 3, items: [PublicRating(id: 'd2', score: 4), PublicRating(id: 'd3', score: 3)]),
        ),
      );
      expect(await vm.loadMore(), isNull);
      expect(vm.state.dataOrNull!.items.map((i) => i.id), ['d1', 'd2', 'd3']);
      expect(vm.hasMore, isFalse);
    });

    test('faydalı: iyimser, sunucu değeriyle düzeltilir; hata geri alır', () async {
      final vm = build();
      await vm.load();
      when(() => repo.like('d1')).thenAnswer((_) async => const Success(RatingLikeResult(liked: true, helpfulCount: 5)));
      expect(await vm.toggleLike('d1'), isNull);
      final d1 = vm.state.dataOrNull!.items.first;
      expect(d1.liked, isTrue);
      expect(d1.helpfulCount, 5);

      when(() => repo.like('d2')).thenAnswer((_) async => const Failure(ValidationException(code: 'degerlendirme.kendi')));
      expect(await vm.toggleLike('d2'), isA<ValidationException>());
      final d2 = vm.state.dataOrNull!.items.last;
      expect(d2.liked, isFalse);
      expect(d2.helpfulCount, 0);
    });

    test('bildir: başarıda "Bildirildi", ikinci kez gönderilmez', () async {
      final vm = build();
      await vm.load();
      when(() => repo.report('d2')).thenAnswer((_) async => const Success<void>(null));
      expect(await vm.report('d2'), isNull);
      expect(vm.state.dataOrNull!.items.last.reported, isTrue);
      await vm.report('d2');
      verify(() => repo.report('d2')).called(1);
    });
  });

  group('ConsentsViewModel', () {
    late _Consents repo;
    final list = [
      const ConsentStatus(type: ConsentType.kvkk, current: false, textId: 'm1', title: 'KVKK'),
      const ConsentStatus(type: ConsentType.disclosure, current: false, textId: 'm2', title: 'Aydınlatma'),
      ConsentStatus(type: ConsentType.privacy, current: true, textId: 'm3', approvedAt: DateTime(2026)),
      const ConsentStatus(type: ConsentType.healthDeclaration, current: false),
    ];

    setUp(() {
      repo = _Consents();
      when(() => repo.consents()).thenAnswer((_) async => Success(list));
    });

    test('bekleyenlerin hepsi işaretlenmeden onaylanamaz; onay hepsini birlikte gönderir', () async {
      when(() => repo.approve(any())).thenAnswer((_) async => const Success(ConsentApproveResult(newCount: 2)));
      final vm = ConsentsViewModel(repo);
      await vm.load();
      expect(vm.pending.map((c) => c.textId), ['m1', 'm2']);
      expect(vm.given.map((c) => c.textId), ['m3']);
      vm.toggle('m1', true);
      expect(vm.canApprove, isFalse);
      vm.toggle('m2', true);
      expect(vm.canApprove, isTrue);
      expect(await vm.approve(), isNull);
      verify(() => repo.approve(['m1', 'm2'])).called(1);
      verify(() => repo.consents()).called(2);
    });

    test('sunucu reddi döner, işaretler kalır', () async {
      when(() => repo.approve(any())).thenAnswer((_) async => const Failure(ValidationException(code: 'onay.gecersiz')));
      final vm = ConsentsViewModel(repo);
      await vm.load();
      vm
        ..toggle('m1', true)
        ..toggle('m2', true);
      expect(await vm.approve(), isA<ValidationException>());
      expect(vm.isChecked('m1'), isTrue);
      expect(vm.state, isA<ViewSuccess<List<ConsentStatus>>>());
    });
  });
}

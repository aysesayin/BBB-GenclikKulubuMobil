import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/content/view_model/home_site_content_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/content/view_model/news_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/faq/view_model/faq_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockContentRepository extends Mock implements ContentRepository {}

NewsItem _n(int i) => NewsItem(id: 'n$i', title: 'Haber $i', slug: 'haber-$i');

void main() {
  late _MockContentRepository repo;

  setUpAll(() => registerFallbackValue(NewsKind.news));

  setUp(() {
    repo = _MockContentRepository();
    when(() => repo.newsCategories(any())).thenAnswer((_) async => const Success([ContentCategory(name: 'Spor', slug: 'spor')]));
  });

  group('FaqViewModel', () {
    test('kategori ile okur; odak sorusu açık gelir; tek soru açık', () async {
      when(() => repo.faq(category: FaqCategory.pool)).thenAnswer(
        (_) async => const Success([FaqItem(id: 'a', question: 'A', answer: 'a'), FaqItem(id: 'b', question: 'B', answer: 'b')]),
      );
      final vm = FaqViewModel(repo, category: FaqCategory.pool, focusId: 'b');
      await vm.load();
      expect(vm.state, isA<ViewSuccess<List<FaqItem>>>());
      expect(vm.openIndex, 1);
      vm.toggle(0);
      expect(vm.openIndex, 0);
      vm.toggle(0);
      expect(vm.openIndex, -1);
    });

    test('boş → ViewEmpty (bölüm çizilmez)', () async {
      when(() => repo.faq(category: any(named: 'category'))).thenAnswer((_) async => const Success(<FaqItem>[]));
      final vm = FaqViewModel(repo, category: FaqCategory.event);
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<FaqItem>>>());
    });

    test('ekran bölümü kategori listesini okumaz; kategori panelde yoksa (400) hata → bölüm çizilmez', () async {
      when(() => repo.faq(category: FaqCategory.tennis)).thenAnswer((_) async => const Failure(ValidationException()));
      final vm = FaqViewModel(repo, category: FaqCategory.tennis);
      await vm.load();
      expect(vm.state, isA<ViewError<List<FaqItem>>>());
      expect(vm.categories, isEmpty);
      verifyNever(() => repo.faqCategories());
    });

    const items = [
      FaqItem(id: 'g1', question: 'G1', answer: 'g', category: 'GENEL'),
      FaqItem(id: 'h1', question: 'H1', answer: 'h', category: 'HAVUZ'),
      FaqItem(id: 'x1', question: 'X1', answer: 'x', category: 'GIZLI'),
      FaqItem(id: 'k1', question: 'K1', answer: 'k', category: 'KAMP'),
      FaqItem(id: 'h2', question: 'H2', answer: 'h', category: 'HAVUZ'),
      FaqItem(id: 'n1', question: 'N1', answer: 'n'),
    ];

    test('tam sayfa: kategoriler panel sırasıyla başlık; bilinmeyen kod listelenir, listede olmayan sonda başlıksız', () async {
      when(() => repo.faq()).thenAnswer((_) async => const Success(items));
      when(() => repo.faqCategories()).thenAnswer(
        (_) async => const [
          FaqCategoryInfo(code: 'KAMP', name: 'Yaz kampı', order: 1),
          FaqCategoryInfo(code: 'HAVUZ', name: 'Havuz', order: 2),
          FaqCategoryInfo(code: 'TENIS', name: 'Tenis', order: 3),
          FaqCategoryInfo(code: 'GENEL', name: 'Genel', order: 4),
        ],
      );
      final vm = FaqViewModel(repo, focusId: 'h2');
      await vm.load();
      final groups = vm.groupsOf(vm.state.dataOrNull!);
      expect(groups.map((g) => g.title), ['Yaz kampı', 'Havuz', 'Genel', null], reason: 'sorusu olmayan Tenis çizilmez');
      expect(groups.map((g) => [for (final i in g.indexes) items[i].id]), [
        ['k1'],
        ['h1', 'h2'],
        ['g1'],
        ['x1', 'n1'],
      ]);
      expect(vm.openIndex, 4, reason: 'odak düz listedeki sırayla tutulur');
    });

    test('tam sayfa: kategori listesi yok (404/hata → depo boş döner) → eskisi gibi tek başlıksız liste', () async {
      when(() => repo.faq()).thenAnswer((_) async => const Success(items));
      when(() => repo.faqCategories()).thenAnswer((_) async => const <FaqCategoryInfo>[]);
      final vm = FaqViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<List<FaqItem>>>());
      final groups = vm.groupsOf(items);
      expect(groups.single.title, isNull);
      expect(groups.single.indexes, [0, 1, 2, 3, 4, 5]);
    });
  });

  group('NewsViewModel', () {
    test('ilk sayfa + kategoriler; daha fazlası atla ile, tekrar eden atılır', () async {
      when(() => repo.news(kind: NewsKind.news, limit: 20)).thenAnswer((_) async => Success([for (var i = 0; i < 20; i++) _n(i)]));
      when(() => repo.news(kind: NewsKind.news, offset: 20, limit: 20)).thenAnswer((_) async => Success([_n(19), _n(20)]));
      final vm = NewsViewModel(repo);
      await vm.load();
      await pumpEventQueue(); // kategoriler listeyi bekletmez, ayrıca gelir
      expect(vm.categories.single.slug, 'spor');
      expect(vm.canLoadMore, isTrue);
      await vm.loadMore();
      expect(vm.state.dataOrNull!.length, 21);
      expect(vm.canLoadMore, isFalse);
    });

    test('kategori ve tür seçimi yeniden okur; boş liste ViewEmpty, hata ViewError', () async {
      when(() => repo.news(kind: NewsKind.news, limit: 20)).thenAnswer((_) async => Success([_n(1)]));
      when(() => repo.news(kind: NewsKind.news, category: 'spor', limit: 20)).thenAnswer((_) async => const Success(<NewsItem>[]));
      when(() => repo.news(kind: NewsKind.announcement, limit: 20)).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = NewsViewModel(repo);
      await vm.load();
      await vm.selectCategory('spor');
      expect(vm.state, isA<ViewEmpty<List<NewsItem>>>());
      await vm.selectKind(NewsKind.announcement);
      expect(vm.category, isNull);
      expect(vm.state, isA<ViewError<List<NewsItem>>>());
      verify(() => repo.newsCategories(NewsKind.announcement)).called(1);
    });
  });

  group('HomeBannersViewModel', () {
    test('şeritler ve görseller ayrılır; kapatma listeden düşer ve kaydedilir', () async {
      when(() => repo.banners()).thenAnswer(
        (_) async => const Success([
          SiteBanner(id: 's', kind: SiteBannerKind.strip, text: 'Duyuru', dismissible: true),
          SiteBanner(id: 'g', kind: SiteBannerKind.image, imageUrl: 'https://x/y.png'),
        ]),
      );
      when(() => repo.dismissBanner(any())).thenAnswer((_) async {});
      final vm = HomeBannersViewModel(repo);
      await vm.load();
      expect(vm.strips.single.id, 's');
      expect(vm.images.single.id, 'g');
      await vm.dismiss(vm.strips.single);
      expect(vm.strips, isEmpty);
      verify(() => repo.dismissBanner('s')).called(1);
    });
  });
}

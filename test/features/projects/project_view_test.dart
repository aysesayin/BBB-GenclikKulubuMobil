import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/projects/project.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/facility.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/registration_status.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/project_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view_model/home_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_projects.dart';
import 'package:bbb_genclik_kulubu_app/features/projects/view/project_view.dart';
import 'package:bbb_genclik_kulubu_app/features/projects/view_model/project_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/projects/widgets/project_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../events/discover_test_app.dart';

const _summary = ProjectSummary(
  id: 'p',
  name: 'Yüzme Bilmeyen Kalmasın',
  slug: 'yuzme-bilmeyen-kalmasin',
  icon: 'swim',
  programCount: 16,
  facilityCount: 4,
);

ProjectProgram _program(String id, String facilityId, String facilityName, {int term = 5}) => ProjectProgram(
  item: ServiceItem(
    id: id,
    title: '$facilityName – Yüzme Bilmeyen Kalmasın – $term. Dönem',
    shortTitle: 'Yüzme Bilmeyen Kalmasın',
    facilityId: facilityId,
    price: 0,
    minAge: 6,
    invited: true,
    registration: const RegistrationStatus(code: RegistrationCode.invited),
  ),
  facilityId: facilityId,
  facilityName: facilityName,
  termName: '2026-2027 Yetişkin Kış Sezonu $term. Dönem',
);

final _page = ProjectPage(
  project: ProjectDetail(
    id: 'p',
    name: 'Yüzme Bilmeyen Kalmasın',
    slug: 'yuzme-bilmeyen-kalmasin',
    icon: 'swim',
    startDate: DateTime(2026, 12),
    programCount: 3,
    facilities: const [
      ProjectFacility(id: 'f', name: 'Fethiye Spor Tesisleri', programCount: 1),
      ProjectFacility(id: 'g', name: 'Gürsu Yüzme Havuzu', programCount: 2),
    ],
  ),
  programs: [
    _program('1', 'f', 'Fethiye Spor Tesisleri'),
    _program('2', 'g', 'Gürsu Yüzme Havuzu'),
    _program('3', 'g', 'Gürsu Yüzme Havuzu', term: 6),
  ],
);

class _FakeRepo implements ProjectRepository {
  _FakeRepo({this.notFound = false, this.highlightList = const []});

  final bool notFound;
  final List<ProjectHighlight> highlightList;

  @override
  Future<ApiResult<ProjectPage>> page(String slug) async => notFound ? const Failure(NotFoundException()) : Success(_page);

  @override
  Future<ApiResult<List<ProjectSummary>>> projects() async => const Success([_summary]);

  @override
  Future<ApiResult<List<ProjectHighlight>>> highlights({required String branch}) async => Success(highlightList);
}

void main() {
  setUpAll(() => initializeDateFormatting('tr'));
  tearDown(sl.reset);

  group('ProjectViewModel', () {
    test('tesis süzgeci: seçili tesisin programları; aynı tesise yeniden basınca hepsi', () async {
      final vm = ProjectViewModel(_FakeRepo(), 'yuzme-bilmeyen-kalmasin');
      await vm.load();
      expect(vm.programsOf(_page), hasLength(3));
      vm.selectFacility('g');
      expect(vm.programsOf(_page).map((p) => p.item.id), ['2', '3']);
      vm.selectFacility('g');
      expect(vm.facilityId, isNull);
      vm.selectFacility('f');
      vm.selectFacility(null);
      expect(vm.programsOf(_page), hasLength(3));
    });

    test('ana sayfadaki kulvardan açılınca o tesis seçili; adres ?tesis= taşır', () async {
      final vm = ProjectViewModel(_FakeRepo(), 'yuzme-bilmeyen-kalmasin', facilityId: 'g');
      await vm.load();
      expect(vm.programsOf(_page).map((p) => p.item.id), ['2', '3']);
      expect(Routes.project('yuzme bilmeyen'), '/kesfet/projeler/yuzme%20bilmeyen');
      expect(Routes.project('yuzme-bilmeyen-kalmasin', facility: 'g'), '/kesfet/projeler/yuzme-bilmeyen-kalmasin?tesis=g');
    });

    test('ortak yaş, hepsi ücretsiz, hepsi antrenör seçer', () {
      expect(ProjectViewModel.commonAge(_page.programs), (min: 6, max: null));
      expect(ProjectViewModel.allFree(_page.programs), isTrue);
      expect(ProjectViewModel.allInvited(_page.programs), isTrue);
      expect(ProjectViewModel.allInvited(const []), isFalse);
    });
  });

  test('Ana sayfa: Projeler bölümü kısayolların hemen ardında; proje yoksa yok', () {
    const shortcut = HomeShortcut(id: 's', label: 'Harita', icon: 'map', link: AppLink(type: 'map'));
    const feed = HomeFeed(shortcuts: [shortcut], projects: [_summary]);
    expect(HomeViewModel.blocksOf(feed), [HomeBlock.shortcuts, HomeBlock.projects]);
    expect(HomeViewModel.blocksOf(feed.copyWith(projects: const [])), [HomeBlock.shortcuts]);
  });

  testWidgets('Proje sayfası: tarih, çipler, antrenör notu, tesis süzgeci ve kartlar', (tester) async {
    sl.registerSingleton<ProjectRepository>(_FakeRepo());
    await pumpDiscoverScreen(tester, const ProjectView(slug: 'yuzme-bilmeyen-kalmasin'));
    await tester.pumpAndSettle();
    expect(find.text('Yüzme Bilmeyen Kalmasın'), findsOneWidget);
    expect(find.text('1 Aralık 2026 tarihinden itibaren'), findsOneWidget);
    expect(find.text('2 tesis · 3 program'), findsOneWidget);
    expect(find.text('Ücretsiz'), findsWidgets);
    expect(find.text('6+ yaş'), findsWidgets);
    expect(find.textContaining('antrenör tarafından seçilir'), findsOneWidget);
    expect(find.text('3 program'), findsOneWidget);
    await tester.ensureVisible(find.text('Gürsu Yüzme Havuzu · 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gürsu Yüzme Havuzu · 2'));
    await tester.pumpAndSettle();
    expect(find.text('2 program'), findsOneWidget);
    expect(find.text('Fethiye Spor Tesisleri'), findsNothing);
    // Tesis seçiliyken kart başlığı dönem: aynı tesis adı tekrar etmez.
    expect(find.text('2026-2027 Yetişkin Kış Sezonu 6. Dönem'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Proje sayfası: proje bitmişse "Proje bulunamadı"', (tester) async {
    sl.registerSingleton<ProjectRepository>(_FakeRepo(notFound: true));
    await pumpDiscoverScreen(tester, const ProjectView(slug: 'bitmis'));
    // Boş durum çiziminde sürekli bir canlandırma var: pumpAndSettle bitmez.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Proje bulunamadı'), findsOneWidget);
  });

  group('Ana sayfa kartı (havuz kulvarları)', () {
    final withLanes = _summary.copyWith(
      facilities: const [
        ProjectFacility(id: 'f', name: 'Fethiye Spor Tesisleri', programCount: 4),
        ProjectFacility(id: 'g', name: 'Gürsu Yüzme Havuzu', programCount: 4),
        ProjectFacility(id: 'k', name: 'Kestel Yüzme Havuzu', programCount: 4),
        ProjectFacility(id: 'm', name: 'Mihraplı Bayanlar Yüzme Havuzu ve Spor Merkezi', programCount: 4),
      ],
    );

    for (final easy in [false, true]) {
      testWidgets('her tesis bir kulvar; 360 px\'te taşmaz${easy ? ' (Kolay)' : ''}', (tester) async {
        await pumpDiscoverScreen(
          tester,
          Scaffold(body: Column(children: [HomeProjects(projects: [withLanes])])),
          size: const Size(360, 780),
          easyMode: easy,
        );
        await tester.pumpAndSettle();
        expect(find.text('Projeler'), findsOneWidget);
        expect(find.text('4 tesis · 16 program'), findsOneWidget);
        for (final n in ['1', '2', '3', '4']) {
          expect(find.text(n), findsOneWidget);
        }
        expect(find.bySemanticsLabel('Gürsu Yüzme Havuzu, 4 program'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('tesisler bilinmiyorsa yalnız proje; iki proje yana kayar', (tester) async {
      await pumpDiscoverScreen(
        tester,
        Scaffold(body: Column(children: [HomeProjects(projects: [_summary, withLanes.copyWith(id: 'q', slug: 'q')])])),
        size: const Size(360, 780),
      );
      await tester.pumpAndSettle();
      expect(find.text('Yüzme Bilmeyen Kalmasın'), findsNWidgets(2));
      expect(find.text('Fethiye Spor Tesisleri'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Havuzlar proje balonu', () {
    setUp(ProjectBubble.resetDismissed);

    const highlight = ProjectHighlight(project: _summary, programCount: 16, facilityCount: 4, free: true);

    // Alt menü yerine 80 px alt dolgu: balon onun [ProjectBubble.gap] üstünde durur.
    Widget screen() => const Scaffold(
      body: SizedBox.expand(),
      floatingActionButton: ProjectBubble(branch: 'yuzme', bottomInset: 80),
      floatingActionButtonLocation: ProjectBubble.location,
    );

    testWidgets('alt kenarın üstünde, sağda; 360 px\'te taşmaz; çarpıyla gizlenir', (tester) async {
      sl.registerSingleton<ProjectRepository>(_FakeRepo(highlightList: const [highlight]));
      await pumpDiscoverScreen(tester, screen(), size: const Size(360, 780));
      await tester.pumpAndSettle();
      expect(find.text('Yüzme Bilmeyen Kalmasın'), findsOneWidget);
      expect(find.bySemanticsLabel('Proje, Yüzme Bilmeyen Kalmasın, 4 havuzda 16 program · Ücretsiz'), findsOneWidget);
      final box = tester.getRect(find.byType(ProjectBubbleCard));
      expect(box.right, moreOrLessEquals(360 - 16));
      expect(box.bottom, moreOrLessEquals(780 - 80 - ProjectBubble.gap));
      expect(box.left, greaterThanOrEqualTo(16 - 1e-6));
      expect(tester.takeException(), isNull);

      await tester.tap(find.bySemanticsLabel('Proje balonunu gizle'));
      await tester.pumpAndSettle();
      expect(find.byType(ProjectBubbleCard), findsNothing);
    });

    testWidgets('proje yoksa hiç çizilmez', (tester) async {
      sl.registerSingleton<ProjectRepository>(_FakeRepo());
      await pumpDiscoverScreen(tester, screen());
      await tester.pumpAndSettle();
      expect(find.byType(ProjectBubbleCard), findsNothing);
    });

    testWidgets('proje kaynağı kayıtlı değilse (ekran testleri) sessizce çizilmez', (tester) async {
      await pumpDiscoverScreen(tester, screen());
      await tester.pumpAndSettle();
      expect(find.byType(ProjectBubbleCard), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

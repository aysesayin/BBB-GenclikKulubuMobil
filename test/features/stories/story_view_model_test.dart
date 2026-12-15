import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/story_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/story_events.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/view_model/story_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockStoryRepository extends Mock implements StoryRepository {}

final _story = Story(
  id: 'sto-genclik-kampi',
  author: 'Gençlik Kulübü',
  publishedAt: DateTime(2026, 10, 16, 8),
  slides: const [
    StorySlide(id: 's1', title: 'Bir'),
    StorySlide(id: 's2', title: 'İki'),
    StorySlide(id: 's3', title: 'Üç'),
  ],
);

void main() {
  late _MockStoryRepository repo;

  setUp(() {
    repo = _MockStoryRepository();
    when(() => repo.detail(any())).thenAnswer((_) async => Success(_story));
    when(() => repo.markSeen(any(), any())).thenAnswer((_) async => const Success<void>(null));
  });

  test('ekrana gelen her segment bir kez "görüldü" gönderilir', () async {
    final vm = StoryViewModel(repo, 'sto-genclik-kampi');
    await vm.load();
    await vm.load();
    expect(vm.count, 3);
    expect(vm.current?.id, 's1');
    verify(() => repo.markSeen('sto-genclik-kampi', 's1')).called(1);
    vm.next();
    vm.previous();
    vm.next();
    verify(() => repo.markSeen('sto-genclik-kampi', 's2')).called(1);
    verifyNever(() => repo.markSeen(any(), 's3'));
  });

  test('ekrana gelen segment Keşfet halkası için olay olarak da bildirilir', () async {
    final events = <StorySlideViewed?>[];
    void listener() => events.add(StoryEvents.viewed.value);
    StoryEvents.viewed.addListener(listener);
    addTearDown(() => StoryEvents.viewed.removeListener(listener));
    final vm = StoryViewModel(repo, 'firsatlar');
    await vm.load();
    vm.next();
    vm.next();
    vm.previous();
    expect(events, [(storyId: 'firsatlar', index: 0), (storyId: 'firsatlar', index: 1), (storyId: 'firsatlar', index: 2)]);
  });

  test('ilk görülmemiş segmentten başlar; hepsi görülmüşse baştan', () async {
    StorySlide seen(StorySlide s) => s.copyWith(seen: true);
    when(() => repo.detail(any())).thenAnswer(
      (_) async => Success(_story.copyWith(slides: [seen(_story.slides[0]), _story.slides[1], _story.slides[2]])),
    );
    final vm = StoryViewModel(repo, 'firsatlar');
    await vm.load();
    expect(vm.index, 1);
    verify(() => repo.markSeen('firsatlar', 's2')).called(1);
    verifyNever(() => repo.markSeen(any(), 's1'));

    when(() => repo.detail(any())).thenAnswer((_) async => Success(_story.copyWith(slides: _story.slides.map(seen).toList())));
    final again = StoryViewModel(repo, 'firsatlar');
    await again.load();
    expect(again.index, 0);
  });

  test('ileri / geri gezinme sınırları ve bitiş', () async {
    final vm = StoryViewModel(repo, 'x');
    await vm.load();
    final g0 = vm.generation;
    vm.previous();
    expect(vm.index, 0, reason: 'ilk segmentte geri = baştan başlat');
    expect(vm.generation, g0 + 1);

    vm.next();
    vm.next();
    expect(vm.index, 2);
    expect(vm.finished, isFalse);
    vm.previous();
    expect(vm.index, 1);
    vm.next();
    vm.next();
    expect(vm.finished, isTrue);
    expect(vm.index, 2);

    final g = vm.generation;
    vm.next();
    vm.previous();
    expect(vm.generation, g, reason: 'bittikten sonra gezinme yok');
  });

  test('duraklatma', () async {
    final vm = StoryViewModel(repo, 'x');
    await vm.load();
    vm.setPaused(value: true);
    expect(vm.paused, isTrue);
    vm.setPaused(value: false);
    expect(vm.paused, isFalse);
  });

  test('segmentsiz hikâye → ViewEmpty, görüldü gönderilmez', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => Success(_story.copyWith(slides: const [])));
    final vm = StoryViewModel(repo, 'x');
    await vm.load();
    expect(vm.state, isA<ViewEmpty<Story>>());
    vm.next();
    expect(vm.finished, isFalse);
    verifyNever(() => repo.markSeen(any(), any()));
  });

  test('hata → ViewError, görüldü gönderilmez', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Failure(NotFoundException()));
    final vm = StoryViewModel(repo, 'x');
    await vm.load();
    expect(vm.state, isA<ViewError<Story>>());
    verifyNever(() => repo.markSeen(any(), any()));
  });

  test('yaş hesabı', () async {
    final vm = StoryViewModel(repo, 'x');
    expect(vm.ageAt(DateTime(2026)), Duration.zero);
    await vm.load();
    expect(vm.ageAt(DateTime(2026, 10, 16, 10)), const Duration(hours: 2));
    expect(vm.ageAt(DateTime(2026, 10, 16, 7)), Duration.zero);
  });

  test('yaş: segmentin kendi yayın anı önce gelir', () async {
    when(() => repo.detail(any())).thenAnswer(
      (_) async => Success(
        _story.copyWith(slides: [_story.slides[0].copyWith(publishedAt: DateTime(2026, 10, 16, 9)), _story.slides[1]]),
      ),
    );
    final vm = StoryViewModel(repo, 'x');
    await vm.load();
    expect(vm.ageAt(DateTime(2026, 10, 16, 10)), const Duration(hours: 1));
    vm.next();
    expect(vm.ageAt(DateTime(2026, 10, 16, 10)), const Duration(hours: 2), reason: 'segmentte yok → hikâyeninki');
  });

  test('mock stories._.json modele çözülür', () {
    final json = jsonDecode(File('assets/mock/stories._.json').readAsStringSync()) as Map<String, dynamic>;
    final story = Story.fromJson(json['data'] as Map<String, dynamic>);
    expect(story.slides.length, 3);
    expect(story.slides.map((s) => s.theme), ['teal', 'buan', 'fresh']);
  });
}

import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const group = HomeStory(id: 'firsatlar', label: 'firsatlar', kind: 'opportunity', slidesSeen: [true, false, false]);

  test('dilimler: sayı, görülme, görülmemiş sayısı', () {
    expect((group.segments, group.segmentSeen(0), group.segmentSeen(1), group.unseen), (3, true, false, 2));
    const single = HomeStory(id: 'sto', label: 'Konser');
    expect((single.segments, single.segmentSeen(0), single.unseen), (1, false, 1));
    expect(single.copyWith(seen: true).unseen, 0);
  });

  test('görüntüleyicide ekrana gelen segmentler görülmüş sayılır', () {
    expect(group.withViewed(const {}), group);
    final some = group.withViewed({1});
    expect(some.slidesSeen, [true, true, false]);
    expect(some.seen, isFalse);
    final all = group.withViewed({1, 2, 5});
    expect(all.slidesSeen, [true, true, true]);
    expect((all.seen, all.unseen), (true, 0));
    expect(const HomeStory(id: 'sto', label: 'Konser').withViewed({0}).seen, isTrue);
  });
}

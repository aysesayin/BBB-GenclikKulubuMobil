import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_item.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_card.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/event_cover.dart';
import 'package:bbb_genclik_kulubu_app/features/events/widgets/sport_photos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'discover_test_app.dart';

/// Ortak karar 0048 "habersiz içerik yok": canlıda gömülü (Unsplash) fotoğraf yok; kapak yokken kurum logosu.
void main() {
  void live() {
    ApiConfig.backend = ApiBackend.live;
    addTearDown(() => ApiConfig.backend = ApiBackend.mock);
  }

  final event = EventItem(
    id: 'evt-1',
    title: 'Basketbol Okulu',
    categoryId: 'spor',
    categoryLabel: 'Spor',
    sport: 'basketbol',
    startsAt: DateTime(2026, 12, 21, 10),
    endsAt: DateTime(2026, 12, 21, 12),
  );

  test('canlıda gömülü fotoğraf yok, demo modunda var', () {
    expect(SportPhotos.of(sport: 'basketbol'), isNotNull);
    live();
    expect(SportPhotos.enabled, isFalse);
    expect(SportPhotos.of(sport: 'basketbol'), isNull);
    expect(SportPhotos.of(sport: '', category: 'Gençlik Kampı'), isNull);
  });

  testWidgets('canlı: kapaksız etkinlik kartı kurum logosunu çizer, gömülü fotoğraf yok', (tester) async {
    live();
    await pumpDiscoverScreen(tester, Scaffold(body: EventCard(event: event, onTap: () {})));
    expect(find.byType(BrandPlaceholder), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('canlı: kapaksız program sayfası üst görseli kurum logosu', (tester) async {
    live();
    await pumpDiscoverScreen(
      tester,
      Scaffold(
        body: EventCover(cover: 'mountain', icon: 'calendar', tone: 'tile1', photo: SportPhotos.of(sport: 'basketbol')),
      ),
    );
    expect(find.byType(BrandPlaceholder), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('demo: kapaksız etkinlik kartı branş fotoğrafını gösterir', (tester) async {
    await pumpDiscoverScreen(tester, Scaffold(body: EventCard(event: event, onTap: () {})));
    expect(find.byType(BrandPlaceholder), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });
}

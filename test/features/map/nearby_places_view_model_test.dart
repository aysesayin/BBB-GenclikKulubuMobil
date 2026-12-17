import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/places/place.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/place_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/map/location/location_provider.dart';
import 'package:bbb_genclik_kulubu_app/features/map/utils/pin_clustering.dart';
import 'package:bbb_genclik_kulubu_app/features/map/view_model/nearby_places_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements PlaceRepository {}

class _MockLocation extends Mock implements LocationProvider {}

const _places = [
  PlaceSummary(id: 'gemlik', name: 'Gemlik GM', lat: 40.4318, lng: 29.1563),
  PlaceSummary(id: 'kozahan', name: 'Kozahan', lat: 40.1838, lng: 29.0641),
  PlaceSummary(id: 'millet', name: 'Millet GSM', lat: 40.2238, lng: 29.0052),
];

void main() {
  late _MockRepo repo;
  late _MockLocation location;

  setUp(() {
    repo = _MockRepo();
    location = _MockLocation();
    when(
      () => repo.nearby(
        lat: any(named: 'lat'),
        lng: any(named: 'lng'),
      ),
    ).thenAnswer((_) async => const Success(_places));
  });

  test('konum alınırsa ona göre en yakından uzağa sıralar', () async {
    const me = LatLng(40.2240, 29.0050); // Millet GSM yanı
    when(() => location.current()).thenAnswer((_) async => const LocationResult(LocationStatus.ok, me));
    final vm = NearbyPlacesViewModel(repo, location);
    await vm.load();

    final items = vm.state.dataOrNull!;
    expect(items.map((e) => e.place.id), ['millet', 'kozahan', 'gemlik']);
    expect(items.first.distanceMeters, lessThan(100));
    expect(vm.usingFallback, isFalse);
    // Liste konumu beklemeden (Bursa merkeziyle) istenir; sıralama cihazda.
    verify(() => repo.nearby(lat: bursaCenter.latitude, lng: bursaCenter.longitude)).called(1);
  });

  test('konum gecikirse liste önce Bursa merkezine göre çizilir, konum gelince yeniden sıralanır', () async {
    const me = LatLng(40.4300, 29.1500); // Gemlik yanı
    final fix = Completer<LocationResult>();
    when(() => location.current()).thenAnswer((_) => fix.future);
    final vm = NearbyPlacesViewModel(repo, location, locationWait: Duration.zero);
    await vm.load();

    expect(vm.state.dataOrNull!.first.place.id, 'kozahan');
    expect(vm.usingFallback, isFalse);
    fix.complete(const LocationResult(LocationStatus.ok, me));
    await pumpEventQueue();
    expect(vm.state, isA<ViewSuccess<List<NearbyPlace>>>());
    expect(vm.state.dataOrNull!.first.place.id, 'gemlik');
    expect(vm.origin, me);
  });

  test('yeniden açılınca son liste bellekten hemen çizilir', () async {
    when(() => location.current()).thenAnswer((_) async => const LocationResult(LocationStatus.denied));
    await NearbyPlacesViewModel(repo, location).load();
    final list = Completer<ApiResult<List<PlaceSummary>>>();
    when(() => repo.nearby(lat: any(named: 'lat'), lng: any(named: 'lng'))).thenAnswer((_) => list.future);
    final vm = NearbyPlacesViewModel(repo, location);
    final loading = vm.load();
    expect(vm.state.dataOrNull!.first.place.id, 'kozahan');
    list.complete(const Success(_places));
    await loading;
  });

  test('izin reddedilirse Bursa merkezine göre sıralar ve geri dönüşü bildirir', () async {
    when(() => location.current()).thenAnswer((_) async => const LocationResult(LocationStatus.denied));
    final vm = NearbyPlacesViewModel(repo, location);
    await vm.load();

    expect(vm.usingFallback, isTrue);
    expect(vm.locationStatus, LocationStatus.denied);
    expect(vm.origin, bursaCenter);
    expect(vm.state.dataOrNull!.first.place.id, 'kozahan');
    verify(() => repo.nearby(lat: bursaCenter.latitude, lng: bursaCenter.longitude)).called(1);
  });

  test('bilinen konum verilirse izin istenmez', () async {
    final vm = NearbyPlacesViewModel(repo, location, knownLocation: const LatLng(40.43, 29.15));
    await vm.load();
    verifyNever(() => location.current());
    expect(vm.state.dataOrNull!.first.place.id, 'gemlik');
  });

  test('Gençlik Merkezleri: yalnız gençlik kategorisi ya da adında "gençlik" geçenler, yakından uzağa', () async {
    when(
      () => repo.nearby(
        lat: any(named: 'lat'),
        lng: any(named: 'lng'),
      ),
    ).thenAnswer(
      (_) async => const Success([
        PlaceSummary(id: 'gemlik', name: 'Gemlik Gençlik Merkezi', lat: 40.4318, lng: 29.1563, icon: 'youth'),
        PlaceSummary(id: 'kozahan', name: 'Kozahan', lat: 40.1838, lng: 29.0641, icon: 'museum'),
        PlaceSummary(id: 'kamp', name: 'Göynükbelen Kampı', lat: 39.9664, lng: 29.0263, icon: 'youth'),
        PlaceSummary(id: 'millet', name: 'Millet GENÇLİK ve Spor Merkezi', lat: 40.2238, lng: 29.0052, icon: 'sport'),
      ]),
    );
    final vm = NearbyPlacesViewModel(repo, location, knownLocation: bursaCenter, only: NearbyPlacesViewModel.isYouthCenter);
    await vm.load();
    // Bursa merkezinden: Millet ~4 km, Göynükbelen ~25 km, Gemlik ~28 km; Kozahan (müze) listede yok.
    expect(vm.state.dataOrNull!.map((e) => e.place.id), ['millet', 'kamp', 'gemlik']);
  });

  test('boş liste → ViewEmpty', () async {
    when(
      () => repo.nearby(
        lat: any(named: 'lat'),
        lng: any(named: 'lng'),
      ),
    ).thenAnswer((_) async => const Success(<PlaceSummary>[]));
    final vm = NearbyPlacesViewModel(repo, location, knownLocation: bursaCenter);
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<NearbyPlace>>>());
  });
}

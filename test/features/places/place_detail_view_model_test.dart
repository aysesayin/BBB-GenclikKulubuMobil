import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/places/place.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/place_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/places/view_model/place_detail_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements PlaceRepository {}

const _place = PlaceDetail(
  id: 'plc-sehir-tiyatrosu',
  name: 'Bursa Şehir Tiyatrosu',
  lat: 40.1921,
  lng: 29.0566,
  gallery: [
    PlaceGalleryImage(tone: 'pink'),
    PlaceGalleryImage(tone: 'teal'),
    PlaceGalleryImage(tone: 'sun'),
  ],
  actions: [PlaceAction(type: PlaceActionType.checkin, title: 'Check-in', buan: 300)],
);

void main() {
  late _MockRepo repo;
  late PlaceDetailViewModel vm;

  setUp(() {
    repo = _MockRepo();
    vm = PlaceDetailViewModel(repo, 'plc-sehir-tiyatrosu');
  });

  test('yükleme başarılı', () async {
    when(() => repo.detail('plc-sehir-tiyatrosu')).thenAnswer((_) async => const Success(_place));
    await vm.load();
    expect(vm.state, isA<ViewSuccess<PlaceDetail>>());
    expect(vm.galleryCount, 3);
  });

  test('yol tarifi yalnız şablondan üretilir', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Success(_place));
    await vm.load();
    final uri = vm.directions!;
    final expected = ApiEndpoints.directionsUrlTemplate.replaceAll('{lat}', '40.192100').replaceAll('{lng}', '29.056600');
    expect(uri.toString(), Uri.parse(expected).toString());
  });

  test('koordinat yoksa yol tarifi yok', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Success(PlaceDetail(id: 'x', name: 'X')));
    await vm.load();
    expect(vm.directions, isNull);
    expect(vm.galleryCount, 1, reason: 'görsel yoksa tek çizim gösterilir');
  });

  test('galeri indeksi sınırlar içinde kalır', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Success(_place));
    await vm.load();
    vm.setGalleryIndex(2);
    expect(vm.galleryIndex, 2);
    vm.setGalleryIndex(9);
    expect(vm.galleryIndex, 2);
    vm.setGalleryIndex(-1);
    expect(vm.galleryIndex, 0);
  });

  test('favori: iyimser çevrilir, sunucunun döndürdüğü durum yazılır', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Success(_place));
    when(() => repo.toggleFavorite(any(), current: any(named: 'current'))).thenAnswer(
      (i) async => Success(!(i.namedArguments[#current] as bool)),
    );
    await vm.load();
    expect(vm.favorite, isFalse);
    final f = vm.toggleFavorite();
    expect(vm.favorite, isTrue, reason: 'iyimser');
    expect(await f, isNull);
    expect(vm.favorite, isTrue);
    expect(await vm.toggleFavorite(), isNull);
    expect(vm.favorite, isFalse);
  });

  test('favori: sunucu reddederse eski duruma döner ve hata verir', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Success(_place));
    when(() => repo.toggleFavorite(any(), current: any(named: 'current')))
        .thenAnswer((_) async => const Failure(ConflictException(serverMessage: 'olmadı')));
    await vm.load();
    final error = await vm.toggleFavorite();
    expect(error, isA<ConflictException>());
    expect(vm.favorite, isFalse);
  });

  test('bulunamadı → ViewError', () async {
    when(() => repo.detail(any())).thenAnswer((_) async => const Failure(NotFoundException()));
    await vm.load();
    expect(vm.state, isA<ViewError<PlaceDetail>>());
    expect(vm.directions, isNull);
  });
}

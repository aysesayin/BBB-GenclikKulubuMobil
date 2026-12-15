import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/interest_option.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/interests_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_interests_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/profile_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/interests/view_model/interests_entry_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/interests/view_model/my_interests_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockInterests extends Mock implements InterestsRepository {}

void main() {
  setUpAll(() => registerFallbackValue(<String>{}));

  group('canlı: hesaptaki ilgi alanları', () {
    test('sunucu kodu → katalog kimliği; harf duyarsız, bilinmeyen atlanır', () {
      expect(LiveInterestsService.idsOf(['SPOR', 'gonulluluk', ' Muzik ', 'UZAY']), {'int-spor', 'int-gonullu', 'int-muzik'});
      // Gidiş-dönüş: yazılan kodlar okununca aynı seçim.
      final ids = LiveInterestsService.codes.keys.toSet();
      expect(LiveInterestsService.idsOf(LiveInterestsService.codesOf(ids)), ids);
    });
  });

  group('canlı: kişisel bilgiler (VatandasDto)', () {
    test('doğum tarihi gün olarak, cinsiyet metin ya da sayı', () {
      final u = ProfileMappers.userProfile(const {'id': 'v', 'ad': 'Deniz', 'soyad': 'Yıldız', 'dogumTarihi': '2006-04-12', 'cinsiyet': 'KADIN'});
      expect(u.birthDate, DateTime(2006, 4, 12));
      expect(u.gender, Gender.female);
      expect(ProfileMappers.gender('ERKEK'), Gender.male);
      expect(ProfileMappers.gender(2), Gender.female);
      expect(ProfileMappers.gender('BELIRTILMEMIS'), Gender.unspecified);
      // Alan hiç yoksa satır çizilmesin diye null.
      final bare = ProfileMappers.userProfile(const {'id': 'v', 'ad': 'Deniz', 'soyad': 'Yıldız'});
      expect(bare.birthDate, isNull);
      expect(bare.gender, isNull);
      expect(ProfileMappers.userProfile(const {'id': 'v', 'dogumTarihi': '2006-04-12T00:00:00Z'}).birthDate, DateTime(2006, 4, 12));
    });
  });

  group('MyInterestsViewModel', () {
    const options = [
      InterestOption(id: 'int-spor', label: 'Spor'),
      InterestOption(id: 'int-muzik', label: 'Müzik'),
      InterestOption(id: 'int-gezi', label: 'Gezi'),
    ];
    late _MockInterests repo;
    late MyInterestsViewModel vm;

    setUp(() {
      repo = _MockInterests();
      when(repo.options).thenAnswer((_) async => const Success(options));
      // Katalogda olmayan kimlik seçime alınmaz.
      when(repo.mine).thenAnswer((_) async => const Success({'int-spor', 'int-eski'}));
      vm = MyInterestsViewModel(repo);
    });

    test('hesaptaki seçim yüklenir; değişince kaydedilebilir, geri alınca değil', () async {
      await vm.load();
      expect(vm.state, isA<ViewSuccess<MyInterestsData>>());
      expect(vm.selected, {'int-spor'});
      expect(vm.dirty, isFalse);
      vm.toggle('int-gezi');
      expect(vm.dirty, isTrue);
      vm.toggle('int-gezi');
      expect(vm.dirty, isFalse);
    });

    test('Kaydet tam listeyi yazar; boş liste de yazılabilir', () async {
      when(() => repo.save(any())).thenAnswer((_) async => const Success(null));
      await vm.load();
      vm
        ..toggle('int-muzik')
        ..toggle('int-spor');
      expect(await vm.save(), isNull);
      verify(() => repo.save({'int-muzik'})).called(1);
      expect(vm.dirty, isFalse);

      vm.toggle('int-muzik');
      expect(await vm.save(), isNull);
      verify(() => repo.save(<String>{})).called(1);
    });

    test('kayıt hatası döner, değişiklik korunur', () async {
      when(() => repo.save(any())).thenAnswer((_) async => const Failure(NetworkException()));
      await vm.load();
      vm.toggle('int-gezi');
      expect(await vm.save(), isA<NetworkException>());
      expect(vm.busy, isFalse);
      expect(vm.dirty, isTrue);
      expect(vm.selected, {'int-spor', 'int-gezi'});
    });

    test('seçim okunamazsa hata durumu', () async {
      when(repo.mine).thenAnswer((_) async => const Failure(NotFoundException()));
      await vm.load();
      expect(vm.state, isA<ViewError<MyInterestsData>>());
    });
  });

  group('InterestsEntryViewModel (profil satırı)', () {
    test('seçim okunursa görünür, uç yoksa (canlıda kurulmadan) gizli', () async {
      final repo = _MockInterests();
      when(repo.mine).thenAnswer((_) async => const Success({'int-spor'}));
      final shown = InterestsEntryViewModel(repo);
      await shown.load();
      expect(shown.visible, isTrue);

      when(repo.mine).thenAnswer((_) async => const Failure(NotFoundException()));
      final hidden = InterestsEntryViewModel(repo);
      await hidden.load();
      expect(hidden.visible, isFalse);
    });
  });
}

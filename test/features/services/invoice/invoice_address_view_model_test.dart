import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/invoice.dart';
import 'package:bbb_genclik_kulubu_app/features/services/invoice/view_model/invoice_address_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'invoice_fakes.dart';

const _valid = InvoiceAddress(city: 'Bursa', district: 'Nilüfer', address: '  Örnek Mah.\n Deneme  Cad. No: 12/3 ');

void main() {
  late FakeInvoiceRepository repo;
  var ops = AccountOps.allOpen;
  AppException? reconnectResult;

  setUp(() {
    repo = FakeInvoiceRepository();
    ops = AccountOps.allOpen;
    reconnectResult = null;
  });

  Future<InvoiceAddressViewModel> build() async {
    final vm = InvoiceAddressViewModel(repo, operations: () async => Success(ops), reconnect: () async => reconnectResult);
    await vm.load();
    return vm;
  }

  test('doğrulama sitedeki kurallarla aynı', () {
    Set<InvoiceAddressField> check(String city, String district, String address) =>
        InvoiceAddress(city: city, district: district, address: address).invalidFields(testAddressOptions);
    expect(_valid.invalidFields(testAddressOptions), isEmpty);
    expect(check('Bursa', 'Konak', 'Örnek Mah. 1. Sok. No: 2'), {InvoiceAddressField.district});
    expect(check('İzmir', 'Konak', 'Örnek Mah. 1. Sok. No: 2'), isEmpty);
    expect(check('', '', '  a        b  '), InvoiceAddressField.values.toSet());
    for (final bad in ['1234567890123', 'Örnek Mah. <b>1</b>', 'Ö${'a' * 250}']) {
      expect(check('Bursa', 'Nilüfer', bad), {InvoiceAddressField.address}, reason: bad);
    }
  });

  test('geçersiz form gönderilmez; alan değişince hatası silinir', () async {
    final vm = await build();
    expect(await vm.save(const InvoiceAddress(city: 'Bursa', district: '', address: 'kısa')), isFalse);
    expect(vm.invalid, {InvoiceAddressField.district, InvoiceAddressField.address});
    expect(repo.sent, isEmpty);
    vm.edited(InvoiceAddressField.district);
    expect(vm.invalid, {InvoiceAddressField.address});
  });

  test('tek satıra indirilip gönderilir; yanıtsız istekte anahtar aynı kalır, yanıt gelince ya da form değişince yenilenir', () async {
    final vm = await build();
    repo.saves = [
      const Failure(NetworkException()),
      const Failure(ValidationException(code: 'fatura_adresi.kaydedilemedi')),
      const Failure(NetworkException()),
      const Success(null),
    ];
    expect(await vm.save(_valid), isFalse);
    expect(vm.error, isA<NetworkException>());
    await vm.save(_valid);
    await vm.save(_valid);
    vm.edited(InvoiceAddressField.address);
    expect(await vm.save(_valid), isTrue);
    final keys = [for (final s in repo.sent) s.$2];
    expect(keys[0], keys[1]);
    expect({keys[1], keys[2], keys[3]}, hasLength(3));
    expect(repo.sent.first.$1.address, 'Örnek Mah. Deneme Cad. No: 12/3');
  });

  test('sunucunun alan hatası alana, engel koduna göre engele, ötekiler genel satıra düşer', () async {
    final vm = await build();
    repo.saves = [const Failure(ValidationException(code: 'fatura_adresi.ilce_gecersiz'))];
    await vm.save(_valid);
    expect(vm.invalid, {InvoiceAddressField.district});
    expect((vm.error, vm.block), (null, null));

    repo.saves = [const Failure(RateLimitException(code: 'fatura_adresi.cok_sik', retryAfterSeconds: 30))];
    await vm.save(_valid);
    expect(vm.error, isA<RateLimitException>());

    for (final (code, block) in [
      ('fatura_adresi.scope_yetersiz', InvoiceAddressBlock.reconnect),
      ('merkezi_kimlik.yeniden_giris', InvoiceAddressBlock.reconnect),
      ('fatura_adresi.kapali', InvoiceAddressBlock.closed),
    ]) {
      final v = await build();
      repo.saves = [Failure(ValidationException(code: code))];
      await v.save(_valid);
      expect((v.block, v.error), (block, null));
    }
  });

  test('izin eskiyse form açılmadan yeniden bağlanma istenir; giriş yenilenince form gelir, vazgeçilirse engel kalır', () async {
    ops = const AccountOps(profileEdit: AccountOpState.reconnect);
    final vm = await build();
    expect(vm.block, InvoiceAddressBlock.reconnect);
    reconnectResult = const CancelledException();
    await vm.reconnect();
    expect((vm.block, vm.error), (InvoiceAddressBlock.reconnect, null));
    reconnectResult = null;
    ops = AccountOps.allOpen;
    await vm.reconnect();
    expect((vm.block, vm.options), (null, testAddressOptions));
  });

  test('liste alınamazsa yeniden denenir; adres metne dökülmez', () async {
    repo.options = const Failure(NetworkException());
    final vm = await build();
    expect(vm.loadError, isA<NetworkException>());
    repo.options = const Success(testAddressOptions);
    await vm.load();
    expect((vm.loadError, vm.options), (null, testAddressOptions));
    expect('$_valid', isNot(contains('Nilüfer')));
  });
}

import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/invoice.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/invoice_repository.dart';

const testAddressOptions = InvoiceAddressOptions(cities: ['Bursa', 'İzmir'], districts: {'Bursa': ['Nilüfer', 'Osmangazi']});

class FakeInvoiceRepository implements InvoiceRepository {
  ApiResult<List<Invoice>> list = const Success([]);
  ApiResult<Uint8List> pdfResult = Success(Uint8List.fromList([1, 2]));
  ApiResult<InvoiceAddressOptions> options = const Success(testAddressOptions);

  /// Sıradaki kayıt yanıtı; son yanıt tekrarlanır.
  List<ApiResult<void>> saves = [const Success(null)];
  final sent = <(InvoiceAddress, String)>[];
  int listCalls = 0;

  @override
  Future<ApiResult<List<Invoice>>> invoices() async {
    listCalls++;
    return list;
  }

  @override
  Future<ApiResult<Uint8List>> pdf(String id) async => pdfResult;

  @override
  Future<ApiResult<InvoiceAddressOptions>> addressOptions() async => options;

  @override
  Future<ApiResult<void>> saveAddress(InvoiceAddress address, {required String key}) async {
    sent.add((address, key));
    return saves.length > 1 ? saves.removeAt(0) : saves.single;
  }
}

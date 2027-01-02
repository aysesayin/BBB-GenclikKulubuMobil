import 'dart:typed_data';

import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/services/invoice.dart';

/// Faturalar ve ödeme öncesi fatura adresi. Mock / yerel modda fatura kesilmez: liste boştur, adres istenmez.
class InvoiceService {
  const InvoiceService();

  Future<ApiResult<List<Invoice>>> invoices() async => const Success([]);

  Future<ApiResult<Uint8List>> pdf(String id) async => const Failure(UnavailableException());

  Future<ApiResult<InvoiceAddressOptions>> addressOptions() async => const Failure(UnavailableException());

  /// [key]: gönderimin `Idempotency-Key`'i.
  Future<ApiResult<void>> saveAddress(InvoiceAddress address, {required String key}) async => const Failure(UnavailableException());
}

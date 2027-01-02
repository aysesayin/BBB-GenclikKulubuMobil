import 'dart:typed_data';

import '../../core/network/api_result.dart';
import '../models/services/invoice.dart';
import '../services/invoice_service.dart';

/// Kişinin faturaları ve fatura adresi. Çocuk oturumunda çağrılmaz (uçlar yetişkine ait, 403).
abstract interface class InvoiceRepository {
  /// Ödemeyle [Invoice.registrationId] ya da [Invoice.duesPaymentId] üzerinden eşleşir.
  Future<ApiResult<List<Invoice>>> invoices();
  Future<ApiResult<Uint8List>> pdf(String id);
  Future<ApiResult<InvoiceAddressOptions>> addressOptions();

  /// Adresi Bursa Hesabı'na yazar. Yanıt alınamazsa aynı [key] ile yeniden denenir.
  Future<ApiResult<void>> saveAddress(InvoiceAddress address, {required String key});
}

class InvoiceRepositoryImpl implements InvoiceRepository {
  InvoiceRepositoryImpl(this._service);

  final InvoiceService _service;

  @override
  Future<ApiResult<List<Invoice>>> invoices() => _service.invoices();

  @override
  Future<ApiResult<Uint8List>> pdf(String id) => _service.pdf(id);

  @override
  Future<ApiResult<InvoiceAddressOptions>> addressOptions() => _service.addressOptions();

  @override
  Future<ApiResult<void>> saveAddress(InvoiceAddress address, {required String key}) => _service.saveAddress(address, key: key);
}

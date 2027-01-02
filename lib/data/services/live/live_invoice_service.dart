import 'dart:typed_data';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/invoice.dart';
import '../invoice_service.dart';
import 'bursa_hesap_session.dart';
import 'mappers/invoice_mappers.dart';

/// Canlı fatura (`faturalarim*`, `auth/bursa-hesap/profil/fatura-adresi*`; sözleşme `mobil-fatura.md`). Yanıtlar
/// önbelleğe yazılmaz; PDF Bearer ister, dış adresi yoktur.
class LiveInvoiceService extends InvoiceService {
  LiveInvoiceService(this._live, {required Future<String?> Function() refreshToken})
    : _session = BursaHesapSession(_live, refreshToken: refreshToken);

  final DioClient _live;
  final BursaHesapSession _session;

  @override
  Future<ApiResult<List<Invoice>>> invoices() => _live.get(LiveEndpoints.invoices, parse: InvoiceMappers.invoices);

  @override
  Future<ApiResult<Uint8List>> pdf(String id) => _live.getBytes(LiveEndpoints.invoicePdf(id));

  @override
  Future<ApiResult<InvoiceAddressOptions>> addressOptions() =>
      _live.get(LiveEndpoints.invoiceAddressOptions, parse: (d) => InvoiceMappers.addressOptions(Json.map(d)));

  @override
  Future<ApiResult<void>> saveAddress(InvoiceAddress address, {required String key}) => _session.run(
    (refresh) => _live.put(
      LiveEndpoints.invoiceAddress,
      body: {'refreshToken': refresh, 'il': address.city, 'ilce': address.district, 'adres': address.address},
      headers: {'Idempotency-Key': key},
      parse: Json.ignore,
    ),
  );
}

import '../../../models/services/invoice.dart';
import 'services_mappers.dart';

/// `FaturamDto` ve `FaturaAdresiSecenekleriDto` → fatura modelleri.
abstract final class InvoiceMappers {
  static List<Invoice> invoices(Object? data) => [
    for (final j in LiveJson.maps(data))
      if (LiveJson.str(j, 'id').isNotEmpty)
        Invoice(
          id: LiveJson.str(j, 'id'),
          registrationId: _text(j, 'kayitId'),
          duesPaymentId: _text(j, 'aidatOdemesiId'),
          status: switch (j['durum']) {
            'KESILDI' => InvoiceStatus.issued,
            'ALICI_BILGISI_BEKLIYOR' => InvoiceStatus.addressNeeded,
            _ => InvoiceStatus.preparing,
          },
          documentNo: _text(j, 'belgeNo'),
          hasPdf: LiveJson.flag(j, 'pdfVar'),
        ),
  ];

  static InvoiceAddressOptions addressOptions(Map<String, dynamic> j) {
    final districts = j['ilceler'];
    return InvoiceAddressOptions(
      cities: LiveJson.strings(j, 'iller'),
      districts: {
        if (districts is Map)
          for (final e in districts.entries)
            if (e.value case final List<Object?> names) '${e.key}': names.whereType<String>().toList(),
      },
      minLength: (j['adresEnKisa'] as num?)?.toInt() ?? 10,
      maxLength: (j['adresEnUzun'] as num?)?.toInt() ?? 250,
    );
  }

  static String? _text(Map<String, dynamic> j, String key) {
    final s = LiveJson.str(j, key).trim();
    return s.isEmpty ? null : s;
  }
}

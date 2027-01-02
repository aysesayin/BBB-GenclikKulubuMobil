import 'package:flutter/foundation.dart';

/// Kartla ödenen kayıt ya da aidatın faturası (`GET faturalarim`, sözleşme `mobil-fatura.md` §3).
enum InvoiceStatus {
  issued,

  /// Fatura adresi eksik: kişi adresini girince kesilir.
  addressNeeded,

  /// Kesilmeyi bekliyor (bilinmeyen durum da böyle gösterilir).
  preparing,
}

@immutable
class Invoice {
  const Invoice({
    required this.id,
    required this.status,
    this.registrationId,
    this.duesPaymentId,
    this.documentNo,
    this.hasPdf = false,
  });

  final String id;
  final InvoiceStatus status;

  /// Ödenen kayıt ya da aidat ödemesi; ikisinden biri doludur.
  final String? registrationId, duesPaymentId;
  final String? documentNo;
  final bool hasPdf;
}

/// Adres formunun sunucudan gelen listeleri ve sınırları (uygulamaya gömülmez).
@immutable
class InvoiceAddressOptions {
  const InvoiceAddressOptions({required this.cities, this.districts = const {}, this.minLength = 10, this.maxLength = 250});

  final List<String> cities;

  /// İlçesi listeden seçilen iller (Bursa); ötekilerde ilçe yazılır.
  final Map<String, List<String>> districts;
  final int minLength, maxLength;
}

enum InvoiceAddressField { city, district, address }

/// Kişinin girdiği fatura adresi. Bursa Hesabı'na yazılır; uygulamada saklanmaz, loglanmaz ([toString] gizli).
@immutable
class InvoiceAddress {
  const InvoiceAddress({required this.city, required this.district, required this.address});

  final String city, district, address;

  /// Gönderilen hâli: ilçe ve adres tek satır, fazla boşluksuz.
  InvoiceAddress get normalized => InvoiceAddress(city: city, district: _oneLine(district), address: _oneLine(address));

  static String _oneLine(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

  static final _letter = RegExp(r'\p{L}', unicode: true);

  /// Sunucuyla (ve sitenin `utils/fatura-adresi.ts`'iyle) aynı kurallara uymayan alanlar.
  Set<InvoiceAddressField> invalidFields(InvoiceAddressOptions o) {
    final a = normalized;
    final districts = o.districts[a.city];
    return {
      if (!o.cities.contains(a.city)) InvoiceAddressField.city,
      if (districts != null ? !districts.contains(a.district) : a.district.length < 2 || a.district.length > 64) InvoiceAddressField.district,
      if (a.address.length < o.minLength ||
          a.address.length > o.maxLength ||
          !_letter.hasMatch(a.address) ||
          a.address.contains(RegExp('[<>]')))
        InvoiceAddressField.address,
    };
  }

  @override
  String toString() => 'InvoiceAddress(gizli)';
}

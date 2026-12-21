import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_link.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/child_link_repository.dart';

const consentV1 = ChildConsentText(id: 'm-1', version: 1, title: 'Çocuk profili metni', body: 'Panelden gelen metin.');
const consentV2 = ChildConsentText(id: 'm-2', version: 2, title: 'Çocuk profili metni', body: 'Güncel metin.');

ChildLinkCode linkCode(DateTime expiresAt, {String code = '482913'}) => ChildLinkCode(
  code: code,
  linkId: '0193d000-0000-7000-8000-0000000ada01',
  qrPayload: 'gkcocuk:1:0193d0000000700080000000000ada01:$code',
  expiresAt: expiresAt,
);

const deviceLimitError = ConflictException(
  code: ChildProfileCodes.deviceLimit,
  extras: {
    'cihazSiniri': 3,
    'cihazlar': [
      {'oturumId': 'o-1', 'cihazTipi': 'ANDROID', 'cihazAdi': 'Redmi Note 13', 'sonKullanim': '2026-12-20T10:00:00Z'},
      {'oturumId': 'o-2', 'cihazTipi': 'IOS', 'cihazAdi': 'iPad', 'sonKullanim': '2026-10-01T10:00:00Z'},
    ],
  },
);

/// Elle yönetilen sahte depo: her çağrı kaydedilir; yanıtlar kuyruktan (boşsa başarı).
class FakeChildLinkRepository implements ChildLinkRepository {
  final texts = <ApiResult<ChildConsentText>>[];
  final codes = <ApiResult<ChildLinkCode>>[];
  final links = <ApiResult<void>>[];
  final assigns = <ApiResult<void>>[];

  final linkCalls = <({String code, String? linkId})>[];
  final codeCalls = <({String childId, String consentTextId})>[];
  final assignCalls = <({String childId, String consentTextId})>[];
  int textCalls = 0;

  /// Verilirse `linkThisDevice` bu tamamlanana kadar bekler.
  Completer<void>? linkGate;

  DateTime Function() now = () => DateTime.utc(2026, 12, 21, 10);

  @override
  Future<ApiResult<ChildConsentText>> consentText() async {
    textCalls++;
    return texts.isEmpty ? const Success(consentV1) : texts.removeAt(0);
  }

  @override
  Future<ApiResult<ChildLinkCode>> createLinkCode({required String childId, required String consentTextId}) async {
    codeCalls.add((childId: childId, consentTextId: consentTextId));
    return codes.isEmpty ? Success(linkCode(now().add(const Duration(minutes: 5)))) : codes.removeAt(0);
  }

  @override
  Future<ApiResult<void>> linkThisDevice({required String code, String? linkId}) async {
    linkCalls.add((code: code, linkId: linkId));
    await linkGate?.future;
    return links.isEmpty ? const Success(null) : links.removeAt(0);
  }

  @override
  Future<ApiResult<void>> assignThisDevice({required String childId, required String consentTextId}) async {
    assignCalls.add((childId: childId, consentTextId: consentTextId));
    return assigns.isEmpty ? const Success(null) : assigns.removeAt(0);
  }
}

import 'package:bbb_genclik_kulubu_app/data/models/firm/firm.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/firm_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:mocktail/mocktail.dart';

/// [membershipsNotifier] gerçek repository'nin paylaşılan yetkililik listesini taklit eder.
class MockFirmRepository extends Mock implements FirmRepository {
  final membershipsNotifier = ValueNotifier<List<FirmSummary>>(const []);

  @override
  ValueListenable<List<FirmSummary>> get memberships => membershipsNotifier;
}

const firmA = FirmSummary(id: 'f1', name: 'Kahve Durağı', logoText: 'KD');
const firmB = FirmSummary(id: 'f2', name: 'Kitap Evi', logoText: 'KE');
const offer1 = FirmOffer(id: 'o1', title: 'Filtre kahve %20', discountLabel: '%20', buanReward: 25, stockLeft: 40);
const panelA = FirmPanel(firm: firmA, offers: [offer1], legacyCodes: true);
final usage1 = FirmUsage(requestId: 'r1', offerId: 'o1', offerTitle: 'Filtre kahve %20', usedAt: DateTime(2026, 12, 11, 10, 5), personName: 'Ay*** Y.');

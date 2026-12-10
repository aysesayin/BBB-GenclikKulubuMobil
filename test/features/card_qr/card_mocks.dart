import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/card_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/coupon_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_repository.dart';
import 'package:mocktail/mocktail.dart';

class MockCardRepository extends Mock implements CardRepository {}

/// Kartım › "Kartımla neler var" kaynakları.
class MockUsageOpportunityRepository extends Mock implements OpportunityRepository {}

class MockUsageBuanRepository extends Mock implements BuanRepository {}

class MockUsageCouponRepository extends Mock implements CouponRepository {}

class MockUsageProfileRepository extends Mock implements ProfileRepository {}

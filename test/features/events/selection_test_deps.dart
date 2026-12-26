import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:mocktail/mocktail.dart';

import '../services/svc_fixtures.dart';

class _MockSession extends Mock implements SessionController {}

/// Program sayfasındaki seçimin bağımlılıkları (`sl`): katılımcılar ve gruplar [program]'dan; [signedIn] değilse misafir.
({MockFacilityRepository facility, MockCartRepository cart}) registerSelectionDeps({
  bool signedIn = true,
  ProgramApplication program = const ProgramApplication(programId: 'p1', participants: [kSelf, kChild]),
}) {
  final facility = MockFacilityRepository(), cart = MockCartRepository(), session = _MockSession();
  when(() => facility.programApplication(any())).thenAnswer((_) async => Success(program));
  when(() => session.isAuthenticated).thenReturn(signedIn);
  when(() => session.isGuest).thenReturn(!signedIn);
  when(() => session.user).thenReturn(
    signedIn ? const SessionUser(id: 'usr-demo', firstName: 'Ayşe', lastName: 'Su') : null,
  );
  sl
    ..registerSingleton<FacilityRepository>(facility)
    ..registerSingleton<CartRepository>(cart)
    ..registerSingleton<SessionController>(session);
  return (facility: facility, cart: cart);
}
